# romm-retirement — retire the games leg from the media namespace

The games leg is the only arr-stack domain whose bytes are already obtained outside an arr pipeline. ROMM adds a catalog, two claims, a gateway route, CNPs, ESO payloads and public documentation of game preferences and tracker-adjacent topics. Retiring it is bounded and independent from the larger off-cluster placement decision.

Status: Active. Date: 2026-11-22 (last Status change).

Branch `refine/romm-retirement` from `forgejo/main` `5979c3526`. Delivery: `single-pr`. Test runner: reordered k3d contract sequence (`k3d:up` → `cilium status --wait` → CRDs → pods Ready → `CONFORMANCE_CLUSTER=k3d mise run testing:contract` → `k3d:down`) plus local static gates.
Lane: disposable-full (gateway route, CNP, Flux Kustomization and secret contract wiring are removed; no live mutation).

## Problem

Canonical `forgejo/main` wires `apps/media/romm/base` at `apps/media/production/kustomization.yaml:21,61`, with `romm-data` and `romm-db-data` in the `romm` backup group (`:47-48`), route `romm.athanor.local`, two CNPs, ESO payloads and `contracts/contract.yaml:604,627`. ADR-129 is Proposed; ADR-133 §7 treats the games DAT writer / RomM RO reader as a live exception. The live P6 probe is SIGNAL with 0/13 enrolled volumes fresh and 36 unenrolled, so no PVC deletion is allowed until restore is proven.

## Specs

- **S1** "Creo que quizás es mejor simplemente evitarlo" — no ROMM, ROM catalog, emulator deployment narrative or game titles remain in the public repo's current tree. Check: `git grep` over HEAD finds no active `apps/media/romm`, no `romm.athanor.local`, no concrete game titles in docs/ODD, and public stubs replace them.
- **S2** "los videojuegos no necesitan un ARR Pipeline" — the games acquisition leg is retired as a workload: `apps/media/games/` CronJob/publisher and ROMM are removed from Flux. Check: `kustomize build` has no games/romm resources and no CNP/HTTPRoute/ESO for them.
- **S3** "Ya con Beams Layer tengo todo el bytes necesario descargados con todo browser" — bytes are declared as already owned locally; this slice creates no replacement acquisition workload. Check: no new HelmRelease/CronJob; ADR records the boundary as human/local ingest.
- **S4** "sacar ROM M Retirement Independientemente de eso" — this ODD does not decide the larger placement migration. Check: ADR-114/117 untouched; no Podman/VPS decision in the diff; larger migration stays a follow-up.
- **S5** "el ROM deployment simplemente sería pasar esos juegos que tengo legalmente comprados al emulator" — before any PVC delete, restore of `romm-data` and `romm-db-data` must be proven on isolated state. Check: handoff records backup object ids, restore target, checksum/file-count verdict and a human-authorized delete gate. No delete before that evidence exists.
- **S6** "no sé si incluso jugar tus propios juegos en un ROM M es visto de una manera polémica en la colectividad" — privacy cleanup is L1/L2, not runtime-only: ODD tasks, research, guides, skill and concrete titles move to vault/private repo with public stubs. Check: no concrete titles or tracker-domain handoff in the public tree; history rewrite is explicitly out of scope.

## Tasks

- T1 [ ] S1,S5 — backup/restore proof for `romm-data` and `romm-db-data`; no deletion before green restore. Route: delegated. Commit: TBD.
- T2 [x] S2,S4 — ADR: ADR-129 → superseded by ADR-139, new ADR with partial supersede of ADR-133 §7, games-domain boundary recorded; ADR-114/117 untouched. Route: delegated. Commit: TBD.
- T3 [x] S1,S6 — L1/L2 privacy cleanup of games/ROMM docs, ODD tasks, skill and titles; public stubs only. Route: delegated. Commit: TBD.
- T4 [ ] S1,S2,S3 — retire workloads: Flux entries, HelmRelease, CNPs, route, ReferenceGrant, ESOs, RecurringJobs, `apps/media/games/`, scripts/tests and brokered contract removal. Route: delegated. Commit: TBD.
- T5 [ ] S1-S6 — local gates + reordered k3d contract validation; report zero FAIL and signal honestly. Route: inline. Commit: TBD.
- T6 [ ] S1-S6 — PR, fresh review, merge, tracker close and `limpia`. Route: inline. Commit: TBD.

## Log

- L1 (user, verbatim, 2026-11-22): "Ok pero entonces A pesar de que quizás tenemos que hacer un análisis más grande sobre otras ramas del Arstack que deberíamos borrar y mover de fuera del clúster Tenemos la información suficiente y es viable ejecutar un flujo OTD para sacar ROM M Retirement Independientemente de eso o debería esperar a esa operación más grande y hacer el retirement más grande?"
- L2 (user, verbatim, 2026-11-22): "Pero ya que es polémico, sería quizá mejor idea ni siquiera mencionar nada de ROM en Kubernetes o incluso sacar todo lo de videojuegos, ya que los videojuegos no necesitan un ARR Pipeline. Ya con Beams Layer tengo todo el bytes necesario descargados con todo browser. Y quizá podríamente eliminar todo ROMM del clúster. ¿Qué opinas? Ya que el tener ROM M, aunque sea justificado vía documentación que dice que tengo mis juegos comprados y los emulo, ya parece algo sensible en Estados Unidos, como acabas de decir, ¿cierto? Creo que quizás es mejor simplemente evitarlo. Si me confundo o entiendo mal, dame tu feedback."
- L3 (decision, 2026-11-22): fresh `ask_user_choice` selection — "Abrir ROMM retirement ya": ODD lane with backup/restore first gate, ADR and L1/L2 cleanup included. Larger placement migration stays separate.
- L4 (evidence, 2026-11-22): canonical footprint listed in `## Problem`; P6 live SIGNAL means restore proof is a hard gate, not a formality. k3d validation must use the reordered sequence proven in the media-RBAC slice; the `k3d:loop` full connectivity gate is known to treat informational DNS/egress failures as fatal.
- L5 (state, 2026-11-22): T2/T3 handoff `odd/media-romm-retirement/handoff/docs-privacy.md` — ADR-139 + atomic INDEX, ADR-129 superseded, ADR-133 §7 partial; 23 originals copied to private vault; public stubs and sanitized indexes; check-adr PASS 7/7 over 137 files, plan checks PASS, `diff --check` exit 0. No apps/contracts/scripts/tests touched.
- L6 (blocked, 2026-11-23): T1 drill executed by agent under explicit human authorization. `odd/media-romm-retirement/handoff/restore-drill.sh` and `restore-drill-evidence.md` created and run. Preflight PASS; both `longhorn-bak` snapshots (`romm-data-bak-20261122` UID `40b5e43f-3001-447c-9116-e05ef89f9a70`, `romm-db-data-bak-20261122` UID `49b19e1c-f2e3-4203-b26e-3d4110eee852`) remained `readyToUse=false`. Root causes: RustFS S3 `10.43.53.236:9000` i/o timeout and earlier `longhorn-admission-webhook` no endpoints. No drill PVC/pod/snapshot was created; originals still Bound on their original UUIDs. Verdict BLOCKED before restore. Retained bak snapshots are NOT usable backups; a future retry needs healthy S3/webhook and fresh snapshot names. No delete gate was opened.
- L7 (user, verbatim, 2026-11-23): "ejecuciones del arrestack en el clúster así una vez termine y tengas etapada una infra buena ahí analizo el retirement de todo lo demás te parece correcto esto y si es así puedes hacer el save en engram y documentation correspondiente para así no dependo de guardar esta sesión y también dame un consejo rápido según todo el contexto que hemos creado y tenés con tu criterio es muy probable que también requiera eliminar más engines del arr stack del clúster o solo el ROM M de videojueg sería el elegido a retirar?"
- L8 (decision, 2026-11-23): broader arr-stack retirement is DEFERRED until this slice closes and the live backup platform is healthy. Keep Radarr/Lidarr/Prowlarr/Jellyfin/Navidrome/Komga/Bazarr/Soularr and the shared `media` namespace in-cluster for now. ROMM/games remains the only engine selected for retirement in this lane. The RustFS S3 + Longhorn webhook failure is an infrastructure repair task, not by itself a reason to move workloads off-cluster. Any later engine retirement must be evidence-driven: measured maintenance or privacy exposure that L1/L2 cleanup cannot solve.
