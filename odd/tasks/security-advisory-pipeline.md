# ODD B — Security advisory entity alert pipeline

Status: Active. Base forgejo/main (new lane). Parent plan: `odd/rss-intelligence/b-security-advisory-pipeline.md`.
Risk: item 2 (security advisory classification), item 3 if alert routing or agent publisher changes.

## Specs

S1. "Cybersecurity News es muy importante. Por ejemplo, hay vulnerabilities en el kernel o en engine X y demás engines que uso diariamente. Y de las que me gustaría estar aware."
S2. "E incluso me gustaría una programación agéntica para un Entify Alert Pipeline. Agéntic Oriented para que los agentes tengan ya vendoreada la data. Cuando hay una Cybersecurity News que demanda un análisis del repo Homelab y todo mi Linux Host en general."
S3. "estoy en artix linux y voy a usar arch linux así que vamos a usar pacman"
S4. "repo homelab."
S5. "analizar deply el alerts pipeline standard y fíjate si necesitamos crear una nueva política antify o no lo que conllevaría un ADR y cambio arquitectural"

## Tasks

T1 [x] S1-S5 — Implement vendored inventory SSOT, advisory normalizer/matcher, fixture tests and human-gated report artifact; route: gentle-ai-worker; commit: this slice.
T2 [x] S2, S3 — Parent verification: tests, static gates, no false `not_affected`, no mutation/publisher; route: parent inline; commit: this slice.
T3 [x] S1, S2 — Independent verifier for security classification risk; route: gentle-ai-verify; commit: this slice.
T4 [ ] S1-S5 — CI, merge and post-merge proof; route: parent inline; commit: pending.
T5 [ ] S1 — Clean owned merged lane with `limpia` token; route: parent inline; commit: n/a.

## Log

L1 (user, verbatim): "ok, si podes ejeuctgar ambos en paralelo seria lo mejor, ejecutá"
L2 (plan source): `odd/rss-intelligence/b-security-advisory-pipeline.md` and `docs/guides/rss-security-host-inventory.md` are normative annexes.
L3 (boundaries): deterministic matching first; no patch, reboot, upgrade, cluster mutation, ntfy topic, ADR or standing agent publisher. Human gate owns any issue/PR publication.

L4 (implementation and verification): worker delivered inventory SSOT, stdlib Atom normalizer/matcher, 10 fixture tests and operator guide. Parent corrected one verifier blocker: malformed bounds such as `>= nonsense < 9` became `not_affected`; now non-exact bounds return `unknown`. Final checks: 11/11 tests, py_compile, diff check PASS. Independent verifier returned GO after the fix, confirming Artix ambiguity, human gate, no publisher and no new ntfy topic. Live read-only dry-run against Arch advisory feed produced 15 findings, all `unknown` (conservative for Artix), `publish=false`, `human_gate=true`, no report artifact.
