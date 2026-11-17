---
name: jev-decide-router
description: "Trigger: jev decide, shadow router, easy/hard tier, jev-1.13-free consultation. Shadow-mode difficulty consultation for gentle-shell delegations: consult the jev_consult.py script, log the decision, never act on it."
license: Apache-2.0
metadata:
  author: aner
  version: "0.3.0"
  status: experimental
  tags: "jev,shadow-router,easy-hard,consultation"
  adr: ""
---

# Jev Decide Router (shadow mode)

Consult `jev-1.13-free` as an easy/hard difficulty signal on gentle-shell
delegations. **Observe-only**: the router NEVER changes the model used for any
turn. The orchestrator consults, logs, and proceeds with the originally
selected model.

## Activation Contract

Apply when a gentle-shell delegation is about to run and a difficulty signal is
wanted for measurement. Output feeds the shadow log only — never the model
choice. Never mutate delegation state here beyond appending one log line.

## Hard Rules

- **Shadow never acts.** The consultation result MUST NOT alter the model used
  for any turn. Actions taken are identical with and without consultation
  (consult-without-act). Any systemone failure (non-200, timeout, 429) MUST
  degrade to a silent skip — never a retry loop, never a model switch.
- **Log hashes and lengths only.** Each decision line carries `prompt_hash +
  prompt_len + decision + confidence + latency_s + http_status`. Never log
  prompt text, prompt PII, or secret values — key names/paths only.
- **Fail-open, single attempt.** One classification call per delegation, no
  retry on 429/5xx (the prior eval used at most one 429 retry inside the
  measurement harness only, never in the shadow path). A null/parse failure is
  logged as `decision: null` and skipped silently. After any failure the
  script skips network for 60s (post-failure budget) and returns null.
- **Measurement lives in `/tmp`.** Shadow logs go to
  `~/.local/share/jev-shadow/decisions.jsonl` (repo untouched, survives reboots —
  moved off `/tmp` in L21 so a forgotten checkpoint costs nothing). Verify with
  `rg -i 'key|token|secret|bearer' ~/.local/share/jev-shadow` — expect no credential
  material.
- **Consult the script, not a role.** `jev-1.13-free` is a classifier
  (decision endpoint), not a chat model, so there is no model role to invoke.
  Consultation means running `jev_consult.py` (same directory). This skill never
  edits model registries, provider stanzas, or credential stores.

## Decision Gates

| Need | Decision | Action |
|---|---|---|
| About to delegate and want a difficulty signal | Consult, log, proceed with original model | Execution Steps §1–3 |
| Consultation fails (non-200/timeout/429/unparseable) | Silent skip, zero user-visible errors | Log `decision: null`, continue |
| Asked to route actively (easy→cheap model, hard→strong model) | Out of scope — shadow only | Refuse; point at the T3 promote-vs-drop gate |
| Asked where the log lives | `~/.local/share/jev-shadow/decisions.jsonl`, hashes/lengths only | Execution Steps §2 |
| Asked how the consultation works | The script speaks the systemone decision protocol directly (browser UA, 5s timeout) | References §4 |

## Execution Steps

1. **Consult.** Run `jev_consult.py` (this directory) with the delegation
   prompt on stdin or as an argument: one choice question, `easy` (greetings,
   probes, single facts, trivial generations, redirects) vs `hard` (multi-step
   implementation, debugging, reviews, research synthesis, multi-file work).
   Single attempt, timeout 5s, key from `~/.gentle-shell/agent/auth.json`
   (memory only, never printed).
2. **Log.** Append one JSON line to `~/.local/share/jev-shadow/decisions.jsonl`:
   `{"prompt_hash": "<sha256>", "prompt_len": <n>, "decision": "easy|hard|null",
   "confidence": <0-1|null>, "latency_s": <f>, "http_status": <n>}`.
   No prompt text. No secrets.
3. **Proceed.** Continue the delegation with the originally selected model,
   ignoring the consultation result. The audit must show consult-without-act.

## Output Contract

Return: the consultation decision (`easy`/`hard`/`null`), confidence when
present, latency and HTTP status, and the log line appended. Never return
prompt text or credential material.

## References

- `jev_consult.py` — the consultation script (systemone decision protocol,
  browser UA, 5s timeout, 60s post-failure budget, fail-open to silent skip).
- `test_jev_consult.py` — replay gate (≥80%, 0 hard→easy) + outage sim.
- `../jev-shadow-capture/SKILL.md` — how long sessions contribute paired
  consultation/action lines for the shadow experiment.
- Experiment doc lives on branch `feat/jev` only —
  odd/tasks/jev-shadow-router.md, never merged to `forgejo/main`, so no path in
  this tree resolves it; this skill is the stable instrument, decoupled from it.
