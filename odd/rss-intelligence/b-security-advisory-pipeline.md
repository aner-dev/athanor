# Annex B — Security advisory entity alert pipeline

Status: Proposed. Parent track: `odd/tasks/rss-intelligence-program.md`. Risk: item 2 (security advisory classification), item 3 if alert routing or an agent publisher changes.

## Specs

S2. "Cybersecurity News es muy importante. Por ejemplo, hay vulnerabilities en el kernel o en engine X y demás engines que uso diariamente. Y de las que me gustaría estar aware."
S2b. "E incluso me gustaría una programación agéntica para un Entify Alert Pipeline. Agéntic Oriented para que los agentes tengan ya vendoreada la data. Cuando hay una Cybersecurity News que demanda un análisis del repo Homelab y todo mi Linux Host en general."
S6. "estoy en artix linux y voy a usar arch linux así que vamos a usar pacman"
S7. "repo homelab."
S8. "analizar deply el alerts pipeline standard y fíjate si necesitamos crear una nueva política antify o no lo que conllevaría un ADR y cambio arquitectural"

## Tasks

- B1 [ ] S2 — Ingest Arch Linux Security Advisories Atom `https://security.archlinux.org/advisory/feed.atom` into category `security_advisories`; treat Artix as no verified dedicated feed and use pacman-native polling; route: parent inline; commit: pending.
- B2 [ ] S2b, S6 — Create `docs/inventory/rss-watch-targets.yaml` as vendored inventory: host distro/package versions from `pacman -Q`, `pacman -Qu`, `checkupdates`, plus repo declared versions; route: parent inline; commit: pending.
- B3 [ ] S2b — Normalize advisories to `{id, package, affected_range, fixed_version, severity, date, url}` before any LLM step; route: parent inline; commit: pending.
- B4 [ ] S2b — Implement deterministic matcher with classes `affected`, `possible`, `not_affected`, `unknown`; never map missing evidence to `not_affected`; route: parent inline; commit: pending.
- B5 [ ] S2b — Add agent enrichment only after matching: impact summary, affected repo paths, read-only host verification commands and proposed remediation; no patch, reboot, upgrade or cluster mutation; route: parent inline; commit: pending.
- B6 [ ] S7 — Open draft issue or PR in `homelab` with evidence and human gate; route: parent inline; commit: pending.
- B7 [ ] S8 — Reuse existing ntfy topics: `athanor-system` for security/infrastructure, `athanor-services` for apps, `athanor-critical` for KEV/critical; no new topic; route: parent inline; commit: pending.
- B8 [ ] S8 — Do not grant a standing agent publisher; if later required, open a new ADR under ADR-071/ADR-126; route: parent inline; commit: pending.
- B9 [ ] S2b — Test fixture advisories: affected, fixed, ambiguous, unrelated, stale inventory and unparseable input; assert no false `not_affected` and dry-run creates no artifacts; route: parent inline; commit: pending.
- B10 [ ] S2-S8 — Depend on annex A; no implementation before feed foundation is merged; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "ok, crea ADR de miniflux sobre esta decision de 1 usuario-etc. Y obviamente poner el por qué no en el rational. Tenemos que saber por qué rechazamos otras implementaciones. 2: perfecto, alerts pipeline integration pending exec entonces no? 3: Vale, diseña todo lo del host, Arch, Artics, Pac-Man y demás. En un MD file, o no requiere nada de documentación o planificación y ejecución de integración? 4: Luego de responder estas tres cuestiones, ¿necesitas alguna pregunta más? O ya puedes materializar los tres ODD y arrancar en paralelo con tres subagentes Gentle AI Worker cada ODD si se puede?"

L2 (decision): alerts pipeline integration is pending execution. The design reuses existing topics and does not create a new ntfy policy or ADR.

L3 (host design): `docs/guides/rss-security-host-inventory.md` defines the read-only pacman inventory contract; Artix package state is not inferred from Arch advisories without explicit equivalence.

L4 (autonomy): draft issue/PR only. The agent never remediates and never obtains a standing ntfy publisher identity in this annex.
