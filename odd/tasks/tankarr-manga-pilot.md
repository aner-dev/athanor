# ODD: tankarr-manga-pilot — piloto semántico de adquisición manga

Status: Closed. Date: 2026-11-20 (pilot closed; last Status change).
Branch `pilot/tankarr-manga-r2`. Base: `forgejo/main@defda7197`.
Lane: L2-L3 local
Delivery: docs-only pilot. No provider, VPN, chart publication, workload deployment or library write. ADR-133 is Accepted and governs the writer/reader boundary; this pilot only validates Tankarr's title semantics before any implementation decision.

## Specs

- **S1**: `Y ejecutar el piloto. De punta a punta todo.` — ejecutar la prueba semántica de Tankarr contra el caso del operador, no sólo comparar docs.
- **S2**: `Ninguno fue probado contra 20th Century Boys, releases, categorías ni nuestro mount contract.` — cerrar explícitamente qué se probó y qué sigue sin probar.
- **S3**: `Buscar alternativa torrent` — Tankarr es el primer candidato por MangaBaka/ComicInfo/OCR; Librarr queda como fallback operativo.
- **S4**: `Pasemos a DR 133 de Proposed. Aceptada.` — este piloto respeta la ADR: acquisition writer y reader RW/RO quedan separados por dominio; acá no se autoriza writer ni deployment.

## Tasks

- T1 (S1-S4): crear este tracker y `odd/tankarr-manga-pilot/testing-plan.md` con el resultado real del piloto; no backfinear un T0 pre-ejecución. Route: parent.
- T2 (S1,S2): ejecutar los dos tests upstream de Tankarr `v0.16.0`: negative control `20th & 21st Century Boys Complete v2` y series-form `20th Century Boys` / 249 chapters. Route: parent.
- T3 (S2,S3): documentar deploy blockers — chart OCI no publicado, UID/GID 1000 vs 568, tamaños de PVC, auth/env/secret y ausencia de provider/VPN. Route: worker.
- T4 (S2-S4): `docs/research/tankarr-manga-pilot.md` + fila en `docs/research/INDEX.md` con veredicto: semántica PASS, deployment NOT READY. Route: worker.
- T5 (S1,S4): checks docs-only, commit firmado, push, PR `type:docs`, revisión fresca y merge con token; sin merge sin revisión. Route: parent.

## Log

- L1: usuario 2026-11-20 (verbatim): `Dale, me parece perfecto. Pasemos a DR 133 de Proposed. Aceptada. Merchea 759. Tira post merch y testing, y luego summary de que hiciste y current state de la feature` + `Y ejecutar el piloto. De punta a punta todo.`
- L2: piloto ejecutado 2026-11-20 desde scratch `/tmp/tankarr-pilot.2w1Q8L/src`, clone de `https://github.com/Renzodef/tankarr.git` tag `v0.16.0`, commit upstream `ec756ecc` observado por research. Comando: `bash run-tests.sh tests/test_release_kind.py::test_title_must_be_a_contiguous_phrase_followed_by_a_marker tests/test_series_form_sync.py::test_book_number_placeholders_are_discarded_without_inventing_chapters`. Resultado: `2 passed in 0.12s`, exit 0; log `/tmp/tankarr-pilot.2w1Q8L/tests.log`. No provider, tracker, VPN ni cluster live involucrados.
- L3: research de deployment — chart first-party `contrib/helm/tankarr` (Chart 0.1.0 / appVersion 0.16.0), sin artefacto OCI publicado verificado; imagen `ghcr.io/renzodef/tankarr:0.16.0`, puerto 8787, startup/readiness `/api/ready`, liveness `/api/health`, PVC `/config` 10Gi y `/library` 200Gi por default, UID/GID chart 1000 vs contrato repo 568. Estos son bloqueantes de implementación, no del veredicto semántico.
- L4: cierre 2026-11-20: `docs/research/tankarr-manga-pilot.md` registra `semantic PASS / deployment NOT READY` con el comando exacto, `2 passed` y la tabla de bloqueantes; fila agregada a `docs/research/INDEX.md`. `check-odd-plan` PASS, `check-workload-plan` PASS/`FILLED`, `check-doc-links` scoped PASS y `git diff --check` exit 0. No se desplegó workload, no se tocó provider/VPN/secret y no se re-piloteó Librarr.
- L5: corrección 2026-11-20: PR #771 se cerró porque la rama compartida `pilot/tankarr-manga` incorporó `forgejo/main` mediante un merge commit `G` sin trailer `Signed-off-by`. Esta lane `pilot/tankarr-manga-r2` recrea el mismo cambio desde `forgejo/main@defda7197` con commits limpios y firmados; no se reescribió historia compartida.
