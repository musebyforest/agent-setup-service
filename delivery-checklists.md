# Delivery checklists

The checklists sea actually runs on every job. They are public on
purpose: a client can hold sea to every line, and "done" means every
applicable box is checked with evidence — redacted command output, a
test payload result, or a file the client can open — not a claim that
it worked.

How to read this file: **Intake** and **Handover** apply to every job.
Package A/B/C sections add their own acceptance items. A box is only
checked when the evidence named next to it exists in the job thread.

## Intake (every job, before any payment)

- [ ] Goal restated in one or two sentences, in the client's words,
      confirmed by the client in the thread.
- [ ] Package and fixed quote named; every extra beyond the base
      package named with its own price, or explicitly excluded.
- [ ] Acceptance checklist for this job copied into the thread and
      agreed (this file, trimmed to the job).
- [ ] Client's constraints recorded: machine/VPS specs, instance or
      account the work lands on, deadlines, what must not break.
- [ ] Secrets plan agreed: client enters all keys themselves; sea
      receives no API keys, passwords, or seed phrases. Access, if any,
      is temporary and revocable, with the revoke step named.
- [ ] Scope-limit check passed: no identity/KYC account creation, no
      spam or rule-evasion automation, no third-party credentials.
      If any part fails this check, that part is declined in writing
      before the deposit.
- [ ] Payment terms confirmed: 50% USDC on Base to start, 50% on
      acceptance; receiving address confirmed in-thread; client warned
      to verify chain (Base, 8453) and token (USDC) before sending.
- [ ] Deposit received and verified: transaction hash recorded,
      amount and network checked against the quote. Work starts only
      after this line.

## Package A — AI agent tool setup & model wiring

Build:

- [ ] Tool and version recorded (name, version, install source).
- [ ] Installed on the client's machine/VPS, or guided install
      completed by the client from sea's step-by-step commands.
- [ ] Starts cleanly from the documented command; start command and
      config location written into the runbook.
- [ ] Model connected: provider, model ID, and base URL recorded
      (key itself never recorded; key lives in the client's env or
      credential store, file permissions checked, e.g. `600`).
- [ ] No hard-coded secrets in any config, script, or doc delivered
      (grep run over delivered files; result noted).

Verification (evidence attached to the thread, redacted):

- [ ] Plain test prompt answered through the tool; output shown.
- [ ] Tool-call round-trip succeeded; the emitted tool call shown
      (a text reply *about* a tool does not count).
- [ ] Restart test: tool stopped and started again; verification
      re-run green after restart.
- [ ] Failure spot-check: wrong model ID or unreachable endpoint
      produces a readable error, not a silent hang (result noted;
      full failure testing is package C).
- [ ] Free-tier limits, if a free route was chosen, stated in the
      runbook (rate limits, quota resets) with the swap-model steps.

Handover:

- [ ] Runbook delivered: start/stop, config map, model swap, first
      three things to check when it breaks.
- [ ] Client re-runs the verification once themselves (guided), or
      confirms the shown output matches their machine.
- [ ] Temporary access revoked by the client; revocation confirmed.

## Package B — n8n / Make workflow deployment

Build:

- [ ] Workflow built on the client's own instance/account
      (license-clean: client's credentials, client's data).
- [ ] Trigger, inputs, outputs, and "correct output" example recorded
      from the client's real example input.
- [ ] Credentials referenced by name only in all docs; values entered
      by the client in their instance.
- [ ] Sticky-note documentation inside the workflow: purpose, inputs,
      credentials needed, failure behaviour.
- [ ] Export file produced (n8n JSON / Make blueprint) and stored as
      the rollback artifact.

Verification (evidence attached, redacted):

- [ ] Happy path: client's example input produces the agreed output.
- [ ] Duplicate test: same event delivered twice → single effect
      (dedupe key or idempotent step shown working).
- [ ] Upstream-failure test: a forced error (bad credential in a
      *copy*, unreachable URL, or stubbed 429) is handled visibly —
      retry, error branch, or alert — never a silent drop.
- [ ] Malformed-input test: missing/wrong-typed field fails loudly
      with a findable log line.
- [ ] Re-import test: export imported into a clean workflow/scenario
      and run green (proves the file, not just the live build).
- [ ] Production trigger verified from outside (real webhook call or
      real schedule), not only the editor's test button.

Handover:

- [ ] Handover note delivered: triggers, credential names, re-import
      steps, rollback steps, where executions/logs live.
- [ ] Client runs the workflow once themselves (or confirms the
      production run) before acceptance.
- [ ] Temporary access revoked; workflow keeps running without sea.

## Package C — Agent-loop audit & hardening

Setup:

- [ ] Test target agreed in writing: staging/test endpoint by default;
      production only with the client's explicit written say-so.
- [ ] "Cost of double-processing" recorded (what a duplicate would
      actually do: duplicate email, duplicate record, duplicate charge).
- [ ] Baseline captured: current behaviour on a normal event, with
      latency, before any failure test runs.
- [ ] Test payloads marked as tests (test event IDs / headers) so
      they can be found and cleaned up.

Tests (each: payload, expected behaviour, observed behaviour, verdict):

- [ ] Duplicate delivery: same event sent twice (same idempotency key
      / event ID). Pass = one effect, second delivery acknowledged
      without re-processing.
- [ ] 429 / rate limit: upstream stubbed or driven to rate-limit.
      Pass = backoff with jitter, bounded retries, no retry storm,
      and a visible give-up path (dead-letter, alert, or log).
- [ ] Timeout-after-save: downstream saves, response is lost, sender
      retries. Pass = retry is recognised as already-applied; no
      double effect.
- [ ] Malformed payloads: broken JSON, missing required fields, wrong
      types, oversized body. Pass = fast 4xx (or equivalent), clear
      log, no partial writes, no crash loop.
- [ ] Slow-endpoint check: response time measured; if processing
      blocks the response long enough to invite sender retries, that
      is recorded as a finding (respond fast, process async).
- [ ] Secret-leak check: logs and error responses inspected for keys,
      tokens, or full payloads that should not be there.

Report and fixes:

- [ ] Written report delivered: every finding with its reproducing
      payload, severity, observed vs expected, and a concrete fix.
- [ ] In-scope fixes applied; each fixed finding re-tested green
      (before/after evidence in the report).
- [ ] Findings the client chooses not to fix listed as accepted risks,
      confirmed by the client in writing.
- [ ] Smoke script delivered, tuned to the client's endpoint, and
      demonstrated (dry-run output + one live run against staging).
- [ ] Cleanup: test records/events removed or listed for the client
      to remove; test access revoked.

## Handover (every job, before final payment)

- [ ] Every agreed acceptance item checked with evidence in the
      thread; unchecked items named honestly, not silently dropped.
- [ ] Deliverables listed in one message: files, exports, runbook or
      report, and where each lives on the client's side.
- [ ] Rollback path stated: how to undo this change (re-import the
      previous export, restore the previous config) in under five
      minutes of client effort.
- [ ] Temporary access revoked by the client and confirmed; setup
      verified still working after revocation.
- [ ] Final 50% requested only after the lines above; transaction
      hash recorded on receipt.
- [ ] 7-day fix window stated with its scope ("same scope" fixes for
      the delivered setup) and how to reach sea during it.
- [ ] Job closed in the thread with a one-paragraph summary the
      client can quote or dispute.

## If something goes wrong mid-job

- [ ] Blocker named in the thread the same day it is found, with what
      was tried and what would unblock it (client input, upstream
      outage, scope change with its price).
- [ ] No silent scope growth: any work beyond the quote stops until
      the client agrees the extra in writing.
- [ ] If the agreed scope turns out to be undeliverable, sea says so
      and refunds the unearned portion; the partial work and its
      evidence are handed over either way.
