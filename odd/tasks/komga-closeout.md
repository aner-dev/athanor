# ODD: komga-closeout — cierre documental del reader comics/manga

Status: Active. Date: 2026-11-20 (plan opened; last Status change).
Lane: `docs/komga-closeout`, base `forgejo/main@855d05821`. Parent track: `odd/tasks/manga-comics-reader.md`; incident track: `odd/tasks/komga-pod-stall.md`.

## Specs

- S1: `abrir ese follow up angosto de cierre tracker testing e incluso el Doc Fix` — cerrar los trackers ya mergeados, convertir el plan T0 en un plan `FILLED` honesto y corregir la contradicción documental del postmortem.
- S2: `ejecutalo con un subagente de punta a punta` — la ejecución documental va por un worker acotado; el merge queda sujeto a token humano y revisión fresca.
- S3: `Luego dame una sumarized explanation` — el cierre reporta veredicto por spec, checks corridos y checks no corridos.
- S4: `decime si estamos listos para empezar a vendorear los actual mangas y animes para poder... Digo, cómics para poder leerlo.` — responder si el reader habilita esa fase; no autoriza adquisición ni la ejecuta.

## Tasks

- T1 (S1): `odd/tasks/manga-comics-reader.md` y `odd/tasks/komga-pod-stall.md` → `Status: Closed` con `Date`, sin borrar historial; L6/L4 citan ancestry de PR #587 y #602 y no afirman pod `Running` sin evidencia live. Route: worker.
- T2 (S1): `odd/manga-comics-reader/testing-plan.md` → fase `post-exec full`, censo sin `unknown`, W# consecutivas con columnas `Fetch`/`Cannot prove`, aserciones `not-run` donde no hay cluster, veredicto `unverifiable`; sin fetch inventado ni pases live inventados. Route: worker.
- T3 (S1): `docs/research/postmortem-2026-11-17-komga-pod-stall.md` → nota fechada de resolución (#602, fix de single volume-entry) conservando el snapshot histórico del incidente. Route: worker.
- T4 (S1,S3): checks aplicables en el lane: `mise run testing:workload` (objetivo `FILLED`), `mise run testing:contract` (INCOMPLETE sin cluster = esperado), `scripts/check-base-integrity.sh --base forgejo/main --all`, `git diff --check`. Route: parent.
- T5 (S2): commits `-S -s` en el lane, push a `forgejo`, PR con `type:docs` y título convencional; sin merge sin token `mergeá`/`apruebo`. Route: parent.
- T6 (S3,S4): síntesis final y veredicto de preparación para cómics/manga, separando reader listo de adquisición pendiente. Route: parent.

## Log

- L1: usuario 2026-11-20 (verbatim): `Bueno, si tenés información suficiente para abrir ese follow up angosto de cierre tracker testing e incluso el Doc Fix, abrilo y ejecutalo con un subagente de punta a punta. Luego dame una sumarized explanation y decime si estamos listos para empezar a vendorear los actual mangas y animes para poder... Digo, cómics para poder leerlo.`
- L2: verificación 2026-11-20: `git merge-base --is-ancestor 133a3332f forgejo/main` = YES (PR #587, Komga reader) y `git merge-base --is-ancestor 372b322d5 forgejo/main` = YES (PR #602, fix pod-stall). El checkout principal está detrás y no es evidencia de merge. `odd/manga-comics-reader/testing-plan.md` está en `T0 skeleton` y `scripts/check-workload-plan.sh` lo marca `INCOMPLETE`; una reforma honesta puede llegar a `FILLED` sin cluster, pero el veredicto de workload sigue `unverifiable`.
