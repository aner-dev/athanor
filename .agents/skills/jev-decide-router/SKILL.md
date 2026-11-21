---
name: jev-decide-router
description: "Trigger: jev decide, shadow router, easy/hard tier, jev-1.13-free consultation, jev gate exit code. Shadow-mode difficulty consultation for gentle-shell delegations: consult the jev_consult.py script, log the decision, never act on it by default; an opt-in `--gate` exit-code instrument exists but nothing wires it."
license: Apache-2.0
metadata:
  author: aner
  version: "0.4.0"
  status: experimental
  tags: "jev,shadow-router,easy-hard,consultation,gate"
  adr: ""
---

# Jev Decide Router (shadow mode, opt-in gate)

Consult `jev-1.13-free` as an easy/hard difficulty signal on gentle-shell
delegations. **Default stays observe-only**: the router NEVER changes the model
used for any turn. The orchestrator consults, logs, and proceeds with the
originally selected model.

Since 0.4.0 the script also ships an **opt-in `--gate` instrument** (exit codes
instead of advice). Nothing in this repo wires it: no hook, no AGENTS.md rule,
no ODD plan checker, no `wt` hook passes `--gate`. Enabling it anywhere is a
separate, authorized slice subject to the Promotion Gate below.

## Activation Contract

Apply when a gentle-shell delegation is about to run and a difficulty signal is
wanted for measurement. Output feeds the shadow log only — never the model
choice. Never mutate delegation state here beyond appending one log line.

## Hard Rules

- **Shadow never acts by default.** Without `--gate` the consultation result
  MUST NOT alter the model used for any turn, and the process always exits 0.
  Actions taken are identical with and without consultation
  (consult-without-act). Any systemone failure (non-200, timeout, 429) MUST
  degrade to a silent skip — never a retry loop, never a model switch.
- **The gate is a decision aid, not an authority.** `--gate` returns an exit
  code; it never edits a model registry, never spawns a delegation, and never
  becomes the sole reason a turn is downgraded. Exit 2 means "use your own
  default", never "downgrade".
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

## Enforcing Mode (opt-in `--gate`)

Invocation (prompt on stdin, the same call path the tests exercise):

```bash
printf '%s' "$PROMPT" | python3 .agents/skills/jev-decide-router/jev_consult.py \
  --gate --timeout 3 --circuit "$JEV_SHADOW_CIRCUIT"
```

A positional prompt also works, but stdin keeps the text out of `ps`. The exit
code is the gate's whole output for control flow; the JSON line on stdout is
the same shadow-shaped record.

| Exit | Meaning | Caller does |
|---|---|---|
| `0` | `easy` | May use its cheap model — only if that class has no risk floor |
| `1` | `hard` | Uses its strong model; this is a routing signal, NOT an error |
| `2` | fallback: non-200, timeout, unparseable, open circuit, undecided | Uses its own default. Fail-open, never blocks |

- **Exit 1 breaks `set -e`.** Gate callers use explicit checks
  (`case $? in 0) …;; 1) …;; *) …;; esac`), never `set -e` or `&&` chains.
- **Fail-open is structural.** Every error path returns 2 after appending the
  usual hash/len log line; consulting twice in 60s after a failure returns 2
  without touching the network. A broken classifier can cost a decision, never
  a delegation.
- **One attempt, bounded wait.** `--timeout` (default 5 s) bounds the socket
  wait; there is no retry.
- **Missing prompt also exits 2.** `argparse` errors (`ap.error`, e.g. no prompt
  text) exit 2 as well — same direction as fallback, never as downgrade;
  fix the caller, proceed with your default.

### When NOT to use it

1. **Risk-class floor.** Where a hard→easy downgrade is expensive, the model
   floor is set by the risk class, not by a classifier: destructive and
   destructive-adjacent operations, privileged ceremonies (`bao:auth`, host
   root token, mint/seed/rotate), any secret or credential path, merge/PR
   landing, and cluster lifecycles. Those never consult `--gate`.
2. **The classifier errs only toward the unsafe side, and confidence is not a
   floor.** docs/research/decision-models-pplx-test.md §5 (2026-11-19, 160
   calls, $0 — titular jev-1.13-free 76/80=95.0% with 50/50 twin; challenger
   pplx-decider-v1.3:free 75/80=93.8% with 49/50 twin + 1×429 null) records
   4 hard→easy, 0 easy→hard on either side; all four misses are `border-hard`.
   Three were low-confidence (B024 0.28, B029 0.24, B030 0.42) but one was
   **0.84** (B023) — so no confidence threshold makes enforcing safe.
   The safety-twin class was 0 hard→easy (excluding the single 429 null).
   That document lives on branch `feat/jev` (uncommitted at 0.4.0), so no path
   in this tree resolves it; the numbers above are its §5 row.
3. **Anywhere exit 2 would read as "downgrade".** A caller that maps 2→cheap
   inverts the fail-open contract. 2 always means "your default".

## Promotion Gate (before wiring enforcing anywhere)

Every condition must hold, and the wiring is its own authorized slice:

1. **Measured window on real delegations.** Shadow pairs
   (`decisions.jsonl` + `actions.jsonl`) from ≥ ~50 real delegations, with 0
   hard→easy observed at the same timeout/circuit settings the wiring will use.
2. **Replay gate green against a recorded baseline** (`test_jev_consult.py`):
   agreement ≥ 80%, and the hard→easy count compared to the recorded baseline,
   not to an absolute 0 — the surviving 2026-11-19 dataset measures 4
   hard→easy (all `border-hard`), so an absolute-0 assertion cannot pass on it.
3. **No risk-class-floor class in scope** (the list above is excluded by
   construction, not by prompt phrasing).
4. **Rollback is one line:** drop `--gate` from the invocation and the path is
   shadow-only again — no config, no state, no migration.
5. **Explicit human authorization naming the file that gets wired** (AGENTS.md,
   `odd-plan-standard.md`, `check-odd-plan.sh`, a `wt` hook…) — one file per
   step, never a blanket enable.

## Decision Gates

| Need | Decision | Action |
|---|---|---|
| About to delegate and want a difficulty signal | Consult (no `--gate`), log, proceed with original model | Execution Steps §1–3 |
| Consultation fails (non-200/timeout/429/unparseable) | Silent skip, zero user-visible errors | Log `decision: null`, continue |
| A caller wants an exit code instead of advice | Opt-in `--gate` (0 easy / 1 hard / 2 fallback) — instrument only | Enforcing Mode |
| Asked to route actively (wire easy→cheap, hard→strong) | Out of scope for this slice — nothing enables enforcing | Refuse; point at the Promotion Gate |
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
present, latency and HTTP status, the log line appended, and one human-readable
line on stderr (`jev: <easy|hard|undecided> (conf …, …s, http …)`) so usage
surfaces in the session transcript — never prompt text or credential material.

## References

- `jev_consult.py` — the consultation script (systemone decision protocol,
  browser UA, 5s timeout, 60s post-failure budget, fail-open to silent skip;
  opt-in `--gate` for exit codes).
- `test_jev_consult.py` — replay gate (≥80% agreement, hard→easy baseline) +
  outage sim + the `--gate` exit-code and fail-open cases.
- `../jev-shadow-capture/SKILL.md` — how long sessions contribute paired
  consultation/action lines for the shadow experiment.
- Experiment doc lives on branch `feat/jev` only —
  odd/tasks/jev-shadow-router.md, never merged to `forgejo/main`, so no path in
  this tree resolves it; this skill is the stable instrument, decoupled from it.
