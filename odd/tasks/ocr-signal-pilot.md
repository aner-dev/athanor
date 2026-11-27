# ODD — Pilot ocr SIGNAL review (T1 + T2)

Time-boxed evaluation of `alibaba/open-code-review` as a CI SIGNAL reviewer.
Report-only first. Ends at PR; merge needs a separate token (T3 decision).

## Specs

- S1 (LLM): "primero testeamos tailnet local, luego analizamos lo del cloud provider externo" — Phase A runs against the tailnet-local OpenAI-compatible endpoint only. Any cloud endpoint is a new explicit decision, out of scope.
- S2 (scope): "Ancho medible" — workflow triggers on `apps/** + infrastructure/** + scripts/**`, concurrency 1, SIGNAL (never blocks merge).
- S3 (ownership): "Yo vendoreo, vos rotás" — agent vendors glue + image + docs; human owns the 90d `ocr-bot` rotation and PR reviews.
- S4 (execution): "hagamos T1 y todos sus tests, tambien T2 y TODO lo que sea testing e inspection, ejecutá de punta a punta" — T1 build + full test battery + T2 measurement harness, end to end.
- S5 (break-even, from `docs/audits/PR_REVIEW_FUNCTIONALITY_AUDIT_2026-11-26.md`): pilot earns continuation iff over N>=10 representative PRs: `P >= 0.5 actionable` AND `R <= +10 min p95` AND `M <= 2 h/mo`.
- S6 (gates): KeePassXC pop-up authorizes exactly one privileged operation each (root token ops: mint, contract converge materialization). Contract changes follow the brokered path: /tmp proposal -> dry-run -> human applies -> converge -> audit. No cloud fallback, telemetry stays off.

## Tasks

- T1a endpoint proof [route: parent probe; blocks T1b-T1f] — tailnet-local endpoint liveness + tool-calling model check from a job-equivalent network position. RED as of 2026-11-27: `spark-lan` unresolvable from agent shell (node Tailscale DNS disabled), no local Ollama.
- T1b glue vendor [route: worker, surfaces: `tools/ocr-forgejo/**`, `Dockerfile.ocr`, fixtures] — adapt Evobug glue (registry host, `FORGEJO_API_URL` internal, bot login, session prefix, ocr pin to current release).
- T1c ocr-bot identity [route: parent privileged ceremony] — contract proposal, human apply, converge, audit; `host:mint` within manifest ceiling + audit line. Human rotates every 90d.
- T1d job image [route: worker, surfaces: `tools/ocr-forgejo/Dockerfile`, registry docs] — build + push to Forgejo registry + digest pin (never `:latest`).
- T1e workflow SIGNAL [route: worker, surfaces: `.forgejo/workflows/ocr-review.yml`] — path filter (S2), concurrency 1, `/ocr` retrigger, `<!-- open-code-review -->` dedupe, cost knobs.
- T1f tests [route: verifier] — shellcheck/bun tests, yamllint, offline post-review dry-run vs fixtures, base-integrity, zero NEW failures vs baseline (runner infra red is baseline, not signal).
- T2 measurement harness [route: worker, surfaces: `docs/audits/OCR_PILOT_MEASUREMENTS.md`] — precision/recall/latency log; first datapoint is the pilot's own PR. Needs N>=10 real PRs — harness now, verdict later.
- T3 GATE-or-kill — OUT OF SCOPE until T2 green + separate merge token + recorded data-flow decision.

## Log

- L1 (2026-11-27): "dale, hagamos T1 y todos sus tests, tambien T2 y TODO lo que sea testing e inspection, ejecutá de punta a punta. Neceistas algo mas? o tenes toda la info y autorizaccion de mi parte para ejeuctar? autorizado"
- L2 (2026-11-27): Q1 "primero testeamos tailnet local, luego analizamos lo del cloud provider externo"; Q2 "Ancho medible"; Q3 "Yo vendoreo, vos rotás".
- L3 (2026-11-27): T0 `chore/gga-revival` merged as #1029 (`68837fcb6`). Runner infra trunk-red (conmon `exit status 1` on every job incl. `main`) — baseline, not signal.
- L4 (2026-11-27): T1a RED from agent shell — `spark-lan:8000` code 000/unresolvable, Tailscale DNS disabled on athanor-node-01, no `127.0.0.1:11434`. Endpoint identity requested from human; build continues up to the mint/apply gates.
