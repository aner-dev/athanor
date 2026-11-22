# Miniflux storage and resource documentation

Close the deployment documentation gap: explain the storage strategy, why CNPG is the canonical database path, and the measured CPU/RAM footprint.

Status: Active. Date: 2026-11-22.
Branch `docs/miniflux-storage-resources` from `forgejo/main` `465d683b622741333e52b4f8e59e8cfd3e21e0e8`. Delivery: `single-pr`. Test runner: doc diff review plus `scripts/check-adr.sh` (n/a unless ADRs change).
Lane: L2-L3 local (documentation only; no manifest changes).

## Specs

- **S1** User request, verbatim: "cual es la storage strateggy de miniflux y su rationale? No es capaz de servir para responder esta pregunta, claramente tenemos un gap en la documentación sobre el deployment. Así que explícame eso, usamos un CNPG Workflow para miniflux, lo demanda, ¿por qué? Y el resource management, ¿cuánto está consumiendo de RAM y CPU? Eso también tiene que ser documentación." Check: README answers storage strategy, CNPG rationale and measured resource use with sources.
- **S2** Storage decision, verbatim from `docs/research/rss-reader-selection.md:70`: "**Encaje de datos**: PostgreSQL es requisito, no opción — eso es una feature acá porque ya existe el carril CNPG + Barman a `athanor-backups`. Assets ya están previstos en `athanor-media` (ADR-047:17)." Check: the README quotes the decision and explains why CNPG, not sqlite or an embedded DB.
- **S3** Measurement evidence: vmsingle instant and 1h-max queries on 2026-11-22 for namespace `miniflux`, plus authored requests/limits from the HelmReleases. Check: numbers, query shape, timestamp and the "app not healthy" caveat are documented.
- **S4** Repo constraints: no manifest or live mutation, no secret values, signed commits, PR body from template. Check: diff is docs-only plus tracker, commits `%G?=G`.

## Tasks

- T1 [x] S1-S4 — Open lane, write this tracker plus Engram mirror. Route: inline. Commit identity: `fdefecb6004a614cab97ebcfc3af75818cbfbbd2`.
- T2 [x] S1-S3 — Extend `apps/miniflux/base/README.md` with storage strategy, CNPG rationale and measured resource management. Route: inline. Commit identity: `9b7302e166c40d22f01c0e1d8dd8a51b1be9b24c`.
- T3 [ ] S1,S4 — Verify documentation diff and open PR with template body. Route: inline. Commit identity: pending (this slice).

## Log

- L1 (user, verbatim, 2026-11-22): "cual es la storage strateggy de miniflux y su rationale? No es capaz de servir para responder esta pregunta, claramente tenemos un gap en la documentación sobre el deployment. Así que explícame eso, usamos un CNPG Workflow para miniflux, lo demanda, ¿por qué? Y el resource management, ¿cuánto está consumiendo de RAM y CPU? Eso también tiene que ser documentación."
- L2 (evidence, 2026-11-22): Repository doctrine: PostgreSQL is a requirement for Miniflux (`docs/research/rss-reader-selection.md:70`), the embedded Bitnami Postgres was rejected (`:157`), app-template verdict requires CNPG (`:163`), `longhorn-postgres` is the mandated class for CNPG data and WAL (`docs/guides/storage-management.md:99-103`), sqlite is reserved for small single-writer control-plane state (`:145-146`, ADR-079:29,34-35). Sizing `5Gi + 3Gi` follows the linkding precedent (`:128`).
- L3 (evidence, 2026-11-22): vmsingle query `sum(rate(container_cpu_usage_seconds_total{namespace="miniflux",container!="",pod!=""}[5m])) by (pod,container)` and its memory counterpart, instant plus 1h range at step 60s. Peak CPU cores: app 0.00090, gost 0.00011, postgres 0.00872. Peak working set bytes: app 21,225,472 (~20.2Mi), gost 23,937,024 (~22.8Mi), postgres 112,078,848 (~106.9Mi). The app was not serving due to the known DB ingress gap, so its numbers are startup/idle only.
- L4 (decision, 2026-11-22): This lane documents the gap instead of inventing a right-sized envelope. It also removes the stale `PENDING_DIGEST` claim from the README because PR #800 pinned the verified digest, and records the unresolved Barman/backup deviation explicitly rather than claiming canonical compliance.
- L5 (evidence, 2026-11-22): T1 and T2 done — handoff `odd/miniflux-storage-resources/handoff/t2-docs.md` records both signed commits, the exact measurements, and the doc-link gate result. `scripts/check-doc-links.sh` found 8 dead references in unrelated `docs/` files and none in the edited README; the gate is red from pre-existing debt and is not claimed as passing.
