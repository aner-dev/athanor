# ODD C — Miniflux domain profiles

Status: Active. Base forgejo/main (new lane). Parent plan: `odd/rss-intelligence/c-domain-profiles.md`.
Risk: none.

## Specs

S1. "crea ADR de miniflux sobre esta decision de 1 usuario-etc. Y obviamente poner el por qué no en el rational. Tenemos que saber por qué rechazamos otras implementaciones."
S2. "no quiero hacer múltiples instancias de mini flux per domain pero quizá múltiples usuarios es mejor que diferentes categorías en un usuario... me gustaría analizar y saber cuál es la opción de la decisión arquitectural que tiene más potencial a largo plazo en cuanto a resilience maintenance y valor funcional"

## Tasks

T1 [x] S1, S2 — Assert ADR-141 in config and tests: one user, one instance, categories as domain boundaries, hidden non-default domains; route: gentle-ai-worker; commit: this slice.
T2 [x] S1, S2 — Parent verification and live read-only check that category defaults and hidden flags are correct; route: parent inline; commit: this slice.
T3 [ ] S1-S2 — CI, merge and post-merge proof; route: parent inline; commit: pending.
T4 [ ] S1 — Clean owned merged lane with `limpia` token; route: parent inline; commit: n/a.

## Log

L1 (user, verbatim): "ok, si podes ejeuctgar ambos en paralelo seria lo mejor, ejecutá"
L2 (plan source): `odd/rss-intelligence/c-domain-profiles.md` and ADR-141 are normative.
L3 (boundaries): no multiple instances, no multiple users, no upstream feature request in this slice; category navigation is the profile switch.

L4 (implementation and verification): worker added ADR-141 comment block to `feeds.yaml`, a 24-assertion hermetic test and README domain-profile section. Parent fixed the remaining shellcheck SC2016 findings. Final checks: 24/24 tests, `bash -n`, shellcheck and diff check PASS. Live read-only check confirmed `Anime / Manga` is the only hidden category and `Politics / Diplomacy` + `Macro & Central Banks` remain visible defaults.
