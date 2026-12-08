#!/usr/bin/env python3
"""agent-loop-smoke.py — failure-mode smoke tests for YOUR agent webhook.

Sends three benign test payloads to a webhook endpoint you own:

  1. normal      — a well-formed event (sent twice with the same
                   idempotency key to expose duplicate processing)
  2. duplicate   — the exact same event again
  3. malformed   — broken JSON / missing fields

...and reports the HTTP status and latency for each. What you check on
your side: did the duplicate create a second record/email/action? Did
the malformed payload fail loudly (4xx + log) or silently "succeed"?

Safety:
  - DRY-RUN BY DEFAULT. Without --run it only prints what it would send.
  - Only run --run against endpoints you own or are authorised to test.
    Prefer staging. Never point this at someone else's production URL.
  - Payloads are marked with X-Agent-Smoke-Test: 1 and a test event id,
    so they are easy to find and clean up in your logs.
  - No credentials are embedded. If your endpoint needs a token, pass it
    via the SMOKE_TEST_TOKEN environment variable; it is sent as a
    Bearer header and never printed.

Usage:
  python3 agent-loop-smoke.py https://your-staging.example.com/webhook/abc
  SMOKE_TEST_TOKEN=... python3 agent-loop-smoke.py <url> --run

Exit codes: 0 = all requests completed (inspect results yourself),
            1 = a request errored, 2 = bad usage.
"""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid

EVENT_ID = f"smoke-{uuid.uuid4()}"


def build_cases():
    normal = {
        "event_id": EVENT_ID,
        "type": "smoke.test",
        "data": {"message": "hello from agent-loop-smoke", "n": 1},
    }
    return [
        ("normal (1st send)", json.dumps(normal).encode()),
        ("duplicate (same event_id)", json.dumps(normal).encode()),
        ("malformed (broken JSON)", b'{"event_id": "' + EVENT_ID.encode() + b'", "data": '),
        ("missing fields", json.dumps({"event_id": EVENT_ID}).encode()),
    ]


def send(url, body, token, timeout):
    headers = {
        "Content-Type": "application/json",
        "X-Agent-Smoke-Test": "1",
        "X-Idempotency-Key": EVENT_ID,
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, data=body, headers=headers, method="POST")
    start = time.time()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            text = resp.read(300).decode("utf-8", "replace")
            return resp.status, int((time.time() - start) * 1000), text
    except urllib.error.HTTPError as e:
        text = e.read(300).decode("utf-8", "replace")
        return e.code, int((time.time() - start) * 1000), text
    except Exception as e:  # network error, timeout, DNS, ...
        return None, int((time.time() - start) * 1000), f"{type(e).__name__}: {e}"


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("url", help="Your webhook URL (staging strongly preferred)")
    ap.add_argument("--run", action="store_true",
                    help="Actually send the requests (default: dry-run, print only)")
    ap.add_argument("--timeout", type=float, default=15.0)
    args = ap.parse_args()

    if not args.url.startswith(("http://", "https://")):
        print("URL must start with http:// or https://", file=sys.stderr)
        return 2

    token = os.environ.get("SMOKE_TEST_TOKEN", "")
    cases = build_cases()

    print(f"Target      : {args.url}")
    print(f"Event ID    : {EVENT_ID} (same for every case — that's the point)")
    print(f"Auth        : {'Bearer token from SMOKE_TEST_TOKEN' if token else 'none'}")
    print(f"Mode        : {'RUN — requests will be sent' if args.run else 'DRY-RUN — nothing will be sent'}")
    print()

    errors = 0
    for name, body in cases:
        print(f"-- {name}")
        print(f"   payload: {body[:160]!r}")
        if not args.run:
            print("   (dry-run: not sent)")
            continue
        status, ms, text = send(args.url, body, token, args.timeout)
        if status is None:
            errors += 1
            print(f"   ERROR in {ms} ms: {text}")
        else:
            print(f"   HTTP {status} in {ms} ms")
            if text.strip():
                print(f"   body[:300]: {text.strip()[:300]}")
        print()

    print("What to check on your side:")
    print("  1. Duplicate: did 'normal' + 'duplicate' produce ONE effect or two?")
    print("     (Look for two rows/emails/actions with the event ID above.)")
    print("  2. Malformed/missing: 4xx with a clear log line is healthy;")
    print("     HTTP 200 with no trace of the failure is a silent-drop bug.")
    print("  3. Latency: if the endpoint does slow work before responding,")
    print("     senders will time out and retry — that is how duplicates")
    print("     are born. Respond fast, process async, dedupe on event_id.")
    print()
    print("429 / timeout-after-save need server-side cooperation to test")
    print("properly (a stub that rate-limits or saves-then-hangs). That is")
    print("what the audit package in ../README.md sets up with you.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
