# AirVPN activation runbook — one entry point for post-purchase operations

Status: Closed — Date: 2026-11-20
Lane: L2-L3 local
Branch `docs/airvpn-activation-runbook`

## Specs
- **S1**: "Ok, entonces con todo este contexto creo que deberíamos crear una AUBPN Operational Infrastructure MD Markdown File como reference para que le diga a la gente que lea esa md file reference y ejecute todas las operaciones necesarias una vez la AUVPN esté activa, ¿no te parece? Así en vez de pasarle contexto y demás, ya tengo todo el contexto currado en una markdown file. Al comprar AUVPN y activarla, simplemente le digo que me tire todo el step to step."
- **S2**: "Crearlo ahora (recomendado)" — selected delivery: docs-only lane from `forgejo/main`, verify links/checks, push and open PR without merge.

## Tasks
- T1 (S1,S2): write `docs/guides/airvpn-activation-runbook.md` as a sequencer of existing SSOTs, with preconditions, ordered steps, gates and explicit non-goals — Route: implement
- T2 (S1): verify doc links, `check-odd-plan` and repo doc checks; no secret values, no cluster mutation — Route: verify
- T3 (S2): commit, base-integrity check, push and open PR; no merge — Route: verify+deliver

## Log
- L1 (user, verbatim, 2026-11-20): "Ok, entonces con todo este contexto creo que deberíamos crear una AUBPN Operational Infrastructure MD Markdown File como reference para que le diga a la gente que lea esa md file reference y ejecute todas las operaciones necesarias una vez la AUVPN esté activa, ¿no te parece? Así en vez de pasarle contexto y demás, ya tengo todo el contexto currado en una markdown file. Al comprar AUVPN y activarla, simplemente le digo que me tire todo el step to step."
- L2 (2026-11-20, inherited evidence): `forgejo/main@4fb4d8f37` has qBittorrent at `replicas: 0` by decision until a paid VPN exists, AirVPN pre-purchase infra prepared but not activated, Prowlarr with 18 admitted public FQDNs across Nyaa/YTS/LimeTorrents/AnimeTosho, Radarr deployed, no Sonarr in tree, and no general TV indexer admitted. The runbook must sequence those facts without duplicating their doctrine.
- L3 (2026-11-20, T1-T2 evidence): wrote `docs/guides/airvpn-activation-runbook.md` with quick path, nine ordered steps, stop-gates, ownership table, SSOT index, explicit non-goals and the one-line operator handoff prompt; added the guide to `docs/guides/README.md`. `scripts/check-odd-plan.sh odd/tasks/airvpn-activation-runbook.md` → PASS 1 / FAIL 0, exit 0; `git diff --check` → exit 0. `scripts/check-doc-links.sh` on this worktree → 452 files scanned, 6 findings, all pre-existing; the same script on an untouched archive of `forgejo/main` → 451 files scanned, the identical 6 findings. The new guide therefore adds zero NEW dead links. No secret value appears in the new doc; the only key references are variable names and a placeholder.
- L4 (2026-11-20, delivery gate): tracker moved to `Closed` before PR. S1-S2 are covered by T1-T3: a single runbook exists, is indexed and passes shape/link hygiene; live execution remains explicitly post-purchase and operator-gated. Parent owns commit, push and PR; no merge and no cluster mutation in this lane.
