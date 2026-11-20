# PanSofía state pipeline — arr-stack as state producer

Status: Active — Date: 2026-11-20
Lane: L2-L3 local
Branch `feat/pansofia-state-pipeline`

The arr-stack produces read-only P0/P1 state; host agents normalize it into snapshots and PKM note stubs. The PKM owns P3/P4 meaning. There is no reverse channel, no cluster service and no credential crossing.

## Specs
- **S1**: "si, abrilo y ejecutalo en el patron mas optimo, de punta a punta"
- **S2**: "el airstack simplemente sirva como el productor de state y la prima materia es decir el porcentaje de mis películas y series vistas y todo el metadeira tracking que eso es posible eso simplemente crea un state que va a ser integrado al PKM de forma completamente decouped desacoplada y que permitirá ese learning workflow sin ningún acoplamiento que sea desventajoso en seguridad privacidad y anonimidad y obviamente en valor funcional y potencial de uso"
- **S3**: "quiero tener toda la metadata posible scrapeable y o vendoreada por agentes para idealmente tener un aerodapping approach y una local knowledge base."

## Tasks
- T1 (S2,S3): source registry + deterministic state/manifest schema with `url + retrieved_at + sha256 + transform_version`; text-only, no raw dump in git — Route: implement
- T2 (S1,S2): read-only Jellyfin snapshot connector with fake-server tests, derived `watched_ratio` labelled as derived, idempotent diff and no secret output — Route: implement
- T3 (S2): PKM note-stub emitter using the vault's `# verificacion` contract; staging output only, no write to `~/pkm` without a scoped grant — Route: implement
- T4 (S1,S2,S3): write `docs/conventions/pansofia-state-pipeline.md`, workload testing plan and run L2-L3 gates — Route: implement+verify
- T5 (S1): commit, base-integrity check, push and open PR; no merge — Route: verify+deliver

## Log
- L1 (user, verbatim, 2026-11-20): "si, abrilo y ejecutalo en el patron mas optimo, de punta a punta"
- L2 (user, verbatim, 2026-11-20): "el airstack simplemente sirva como el productor de state y la prima materia es decir el porcentaje de mis películas y series vistas y todo el metadeira tracking que eso es posible eso simplemente crea un state que va a ser integrado al PKM de forma completamente decouped desacoplada y que permitirá ese learning workflow sin ningún acoplamiento que sea desventajoso en seguridad privacidad y anonimidad y obviamente en valor funcional y potencial de uso"
- L3 (user, verbatim, 2026-11-20): "quiero tener toda la metadata posible scrapeable y o vendoreada por agentes para idealmente tener un aerodapping approach y una local knowledge base."
- L4 (2026-11-20, inherited evidence): PanSofía is the rector intent of `/home/aner/pkm` (`AGENTS.md:22-25`, glossary `:41-45`); the bridge declares `P0` identity, `P1` derivable cache, `P2` rented reception, `P3` human-only critique and `P4` own reception (`000 - objetivos/puente pansofia biblioteca.md:63-67`) and states "La biblioteca nunca lee el vault". Homelab SSOT `docs/conventions/metadata-enrichment.md` says enrichment is a decoupled operational flow, not a global service, and requires `manifest.jsonl` + `url + retrieved_at + sha256`. The vault note contract (`200 - memoria/SILO - pkm/contrato de nota.md`) requires `# verificacion` with `[x]` + named source or `[!]` + what is missing; no invented claims, no bulk migration.
- L5 (scope boundary): implementation stays inside this homelab worktree. No write to `/home/aner/pkm` or `/home/aner/sysadmin` is authorized in this session; the emitter writes note stubs to a repo-local staging directory. A later scoped grant is required before placing a note in the vault. No live cluster, no Jellyfin real credentials, no secret values and no network scraping in tests.
