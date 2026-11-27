# Annex A — RSS feed foundation

Status: Proposed. Parent track: `odd/tasks/rss-intelligence-program.md`. Risk: none.

## Specs

S3. "Ahora mismo me gustaría que me crees una estructuración y segmentación entre diferentes tópicos que puedo inyectar en RSS. Es decir, además de política, ¿qué de más dominios debería incluir en RSS para informarme?"
S5. "Me gustaría ver noticias sobre economía y política global... Más que nada criptomonedas y los tópicos más relevantes."
S7. "acuérdate que todo es config as code, eso es lo importante. And or through API. Así que prefiero darte mis preferencias humanas through high level language y que con ese prompt vos lo traduzcas en configuración mecánica de mini flocks."

## Tasks

- A1 [ ] S3, S7 — Define `apps/miniflux/config/feeds.yaml` as the SSOT for categories and feeds; route: parent inline; commit: pending.
- A2 [ ] S3 — Map domain categories: `breaking_events`, `politics_diplomacy`, `macro_data_cb`, `markets_fin_stability`, `policy_regulation_law`, `crypto_digital_assets`, `tech_ai_cyber`, `energy_climate_commodities`, `society_demographics_health`, `security_advisories`, `anime_manga`; route: parent inline; commit: pending.
- A3 [ ] S7 — Implement reconcile through Miniflux API: `POST /v1/categories`, `POST /v1/feeds`, `PUT /v1/feeds/{id}/refresh`, `GET /v1/export`; dedupe by URL; disabled not deleted; route: parent inline; commit: pending.
- A4 [ ] S3, S5 — Seed official sources evidenced in `docs/research/rss-domain-taxonomy.md`: Fed, BLS, BEA, BIS, ECB, Eurostat, State Dept, Kremlin, CFR, PIIE, SEC, Bitcoin Core, Ethereum, ANN, MAL and the three YouTube Atom feeds; route: parent inline; commit: pending.
- A5 [ ] S7 — Export OPML as backup while keeping YAML as SSOT because `source_class` and `disabled` need explicit declaration; route: parent inline; commit: pending.
- A6 [ ] S3, S7 — Add fixture tests for new, renamed, removed and duplicate feeds; assert no history deletion and no secret material; route: parent inline; commit: pending.
- A7 [ ] S3 — Validate live Miniflux state read-only against the desired state before declaring done; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "ok, crea ADR de miniflux sobre esta decision de 1 usuario-etc. Y obviamente poner el por qué no en el rational. Tenemos que saber por qué rechazamos otras implementaciones. 2: perfecto, alerts pipeline integration pending exec entonces no? 3: Vale, diseña todo lo del host, Arch, Artics, Pac-Man y demás. En un MD file, o no requiere nada de documentación o planificación y ejecución de integración? 4: Luego de responder estas tres cuestiones, ¿necesitas alguna pregunta más? O ya puedes materializar los tres ODD y arrancar en paralelo con tres subagentes Gentle AI Worker cada ODD si se puede?"

L2 (decision): feed subscriptions are configuration, not UI-owned data. The UI is for reading, starring and history review.

L3 (dependency): annex B consumes `security_advisories`; annex C consumes category IDs produced here. No live mutation happens before review and human approval.
