#!/usr/bin/env bash
# check-free-llm.sh — test an OpenAI-compatible LLM endpoint before you
# build an agent on it.
#
# What it checks:
#   1. GET  /models            — reachable? which models are listed?
#   2. POST /chat/completions  — plain reply + latency
#   3. POST /chat/completions  — tool calling: does the model emit a
#                                tool_call, or just talk about one?
#
# Usage:
#   export LLM_BASE_URL="https://api.example.com/v1"   # your endpoint
#   export LLM_API_KEY="..."                            # your key (env only)
#   export LLM_MODEL="your-model-id"                    # optional
#   ./check-free-llm.sh
#
# Safety:
#   - The API key is read from the environment only. It is never printed,
#     never written to a file, and never passed as a command-line argument.
#   - This script only sends two tiny test prompts to the endpoint you
#     configured. Run it against endpoints you are entitled to use.
#   - Idempotent and read-only: re-running it changes nothing.
#
# Requirements: bash, curl, python3 (used only to parse JSON responses).
# Exit codes: 0 = all checks passed, 1 = a check failed, 2 = bad setup.

set -u

BASE_URL="${LLM_BASE_URL:-}"
API_KEY="${LLM_API_KEY:-}"
MODEL="${LLM_MODEL:-}"
TIMEOUT="${LLM_TIMEOUT:-30}"

fail_setup() { echo "SETUP ERROR: $1" >&2; exit 2; }

[ -n "$BASE_URL" ] || fail_setup "LLM_BASE_URL is not set. Example: export LLM_BASE_URL=\"https://api.example.com/v1\""
[ -n "$API_KEY" ]  || fail_setup "LLM_API_KEY is not set. Export it in your shell; do not paste it into files or chats."
command -v curl    >/dev/null 2>&1 || fail_setup "curl not found"
command -v python3 >/dev/null 2>&1 || fail_setup "python3 not found"

BASE_URL="${BASE_URL%/}"
echo "Endpoint : $BASE_URL"
echo "Model    : ${MODEL:-<auto: first model from /models>}"
echo "Key      : (from environment, ${#API_KEY} chars, not shown)"
echo

# http_call METHOD PATH [JSON_BODY]
# Prints: "<http_code> <latency_ms>" on line 1, response body after.
# The key goes in a header via stdin config so it never appears in argv
# (visible in `ps`) or shell history.
http_call() {
  local method="$1" path="$2" body="${3:-}"
  local start end code out
  start=$(python3 -c 'import time; print(int(time.time()*1000))')
  if [ -n "$body" ]; then
    out=$(printf 'header = "Authorization: Bearer %s"\n' "$API_KEY" | curl -sS \
      --max-time "$TIMEOUT" -K - -X "$method" \
      -H "Content-Type: application/json" \
      --data "$body" -w $'\n%{http_code}' "$BASE_URL$path" 2>&1)
  else
    out=$(printf 'header = "Authorization: Bearer %s"\n' "$API_KEY" | curl -sS \
      --max-time "$TIMEOUT" -K - -X "$method" \
      -w $'\n%{http_code}' "$BASE_URL$path" 2>&1)
  fi
  end=$(python3 -c 'import time; print(int(time.time()*1000))')
  code=$(printf '%s' "$out" | tail -n 1)
  printf '%s %s\n' "$code" "$((end - start))"
  printf '%s' "$out" | sed '$d'
}

overall=0

# --- 1. /models -------------------------------------------------------------
echo "== 1. GET /models =="
resp=$(http_call GET /models)
meta=$(printf '%s' "$resp" | head -n 1)
code=${meta%% *}; ms=${meta##* }
body=$(printf '%s' "$resp" | tail -n +2)
echo "HTTP $code in ${ms} ms"
if [ "$code" = "200" ]; then
  models=$(printf '%s' "$body" | python3 -c '
import json,sys
try:
    d=json.load(sys.stdin)
    ids=[m.get("id","") for m in d.get("data",[]) if isinstance(m,dict)]
    print("\n".join(ids[:20]))
except Exception:
    pass
')
  if [ -n "$models" ]; then
    echo "Models listed (first 20):"
    printf '%s\n' "$models" | sed 's/^/  - /'
    if [ -z "$MODEL" ]; then
      MODEL=$(printf '%s\n' "$models" | head -n 1)
      echo "Auto-selected model: $MODEL"
    fi
  else
    echo "No model list parsed (endpoint may not implement /models)."
    [ -n "$MODEL" ] || fail_setup "No model auto-selected and LLM_MODEL is unset. Set LLM_MODEL and re-run."
  fi
else
  echo "FAILED: /models did not return 200. Body (first 300 chars):"
  printf '%s' "$body" | head -c 300; echo
  overall=1
  [ -n "$MODEL" ] || fail_setup "Cannot continue without a model. Set LLM_MODEL and re-run."
fi
echo

# --- 2. Plain chat ----------------------------------------------------------
echo "== 2. POST /chat/completions (plain) =="
payload=$(MODEL="$MODEL" python3 -c '
import json,os
print(json.dumps({
  "model": os.environ["MODEL"],
  "messages": [{"role":"user","content":"Reply with exactly: PING_OK"}],
  "max_tokens": 32,
  "temperature": 0
}))')
resp=$(http_call POST /chat/completions "$payload")
meta=$(printf '%s' "$resp" | head -n 1)
code=${meta%% *}; ms=${meta##* }
body=$(printf '%s' "$resp" | tail -n +2)
echo "HTTP $code in ${ms} ms"
if [ "$code" = "200" ]; then
  printf '%s' "$body" | python3 -c '
import json,sys
try:
    d=json.load(sys.stdin)
    msg=d["choices"][0]["message"]
    print("Reply:", repr((msg.get("content") or "")[:120]))
    u=d.get("usage") or {}
    if u: print("Usage:", u)
except Exception as e:
    print("Could not parse reply:", e)
'
else
  echo "FAILED. Body (first 300 chars):"
  printf '%s' "$body" | head -c 300; echo
  overall=1
fi
echo

# --- 3. Tool calling --------------------------------------------------------
echo "== 3. POST /chat/completions (tool calling) =="
payload=$(MODEL="$MODEL" python3 -c '
import json,os
print(json.dumps({
  "model": os.environ["MODEL"],
  "messages": [{"role":"user","content":"What is the weather in Paris? Use the get_weather tool."}],
  "tools": [{
    "type": "function",
    "function": {
      "name": "get_weather",
      "description": "Get current weather for a city",
      "parameters": {
        "type": "object",
        "properties": {"city": {"type": "string"}},
        "required": ["city"]
      }
    }
  }],
  "tool_choice": "auto",
  "max_tokens": 256,
  "temperature": 0
}))')
resp=$(http_call POST /chat/completions "$payload")
meta=$(printf '%s' "$resp" | head -n 1)
code=${meta%% *}; ms=${meta##* }
body=$(printf '%s' "$resp" | tail -n +2)
echo "HTTP $code in ${ms} ms"
tool_ok=0
if [ "$code" = "200" ]; then
  tool_ok=$(printf '%s' "$body" | python3 -c '
import json,sys
try:
    d=json.load(sys.stdin)
    msg=d["choices"][0]["message"]
    calls=msg.get("tool_calls") or []
    if calls:
        c=calls[0]
        fn=(c.get("function") or {})
        print("TOOL_CALL_OK")
        print("Tool:", fn.get("name"), "Args:", (fn.get("arguments") or "")[:200], file=sys.stderr)
    else:
        print("NO_TOOL_CALL")
        print("Model replied with text instead:", repr((msg.get("content") or "")[:200]), file=sys.stderr)
except Exception as e:
    print("PARSE_ERROR")
    print("Parse error:", e, file=sys.stderr)
')
  case "$tool_ok" in
    TOOL_CALL_OK) echo "Tool calling: SUPPORTED (real tool_call returned)" ;;
    NO_TOOL_CALL) echo "Tool calling: NOT emitted — model answered in text. An agent loop will stall here; pick a model/endpoint with native tool support."; overall=1 ;;
    *) echo "Tool calling: could not parse response."; overall=1 ;;
  esac
else
  echo "FAILED. Body (first 300 chars):"
  printf '%s' "$body" | head -c 300; echo
  echo "Hint: a 400 mentioning tools/functions usually means this endpoint/model does not accept tool definitions."
  overall=1
fi
echo

echo "== Summary =="
if [ "$overall" = "0" ]; then
  echo "PASS: endpoint reachable, model '$MODEL' replies and emits tool calls."
else
  echo "FAIL: at least one check failed — see above. Common causes: wrong base URL (missing /v1), model without tool support, free-tier rate limit (HTTP 429 — wait and re-run)."
fi
exit "$overall"
