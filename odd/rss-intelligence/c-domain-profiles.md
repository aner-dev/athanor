# Annex C — Domain profiles inside one Miniflux

Status: Proposed. Parent track: `odd/tasks/rss-intelligence-program.md`. Risk: none.

## Specs

S1. "crea ADR de miniflux sobre esta decision de 1 usuario-etc. Y obviamente poner el por qué no en el rational. Tenemos que saber por qué rechazamos otras implementaciones."
S5. "no quiero hacer múltiples instancias de mini flux per domain pero quizá múltiples usuarios es mejor que diferentes categorías en un usuario... me gustaría analizar y saber cuál es la opción de la decisión arquitectural que tiene más potencial a largo plazo en cuanto a resilience maintenance y valor funcional"

## Tasks

- C1 [ ] S1, S5 — Implement ADR-141: one Miniflux user, one instance, categories as domain boundaries; route: parent inline; commit: pending.
- C2 [ ] S5 — Set non-default domains, at minimum `anime_manga`, to `hide_globally: true`; route: parent inline; commit: pending.
- C3 [ ] S5 — Keep politics/macro visible in the default Unread view; route: parent inline; commit: pending.
- C4 [ ] S5 — Do not create multiple Miniflux instances and do not create extra Authelia users for reading domains; route: parent inline; commit: pending.
- C5 [ ] S5 — Consume category IDs from annex A's YAML registry and reconcile them through the Miniflux API; route: parent inline; commit: pending.
- C6 [ ] S5 — Document that profile switching is category navigation, not identity switching; route: parent inline; commit: pending.
- C7 [ ] S1 — Record future triggers requiring ADR-141 review: multiple humans, per-domain retention/auth, upstream host-bound profiles; route: parent inline; commit: pending.
- C8 [ ] S5 — Test category creation, `hide_globally`, default view not polluted and category view accessible; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "ok, crea ADR de miniflux sobre esta decision de 1 usuario-etc. Y obviamente poner el por qué no en el rational. Tenemos que saber por qué rechazamos otras implementaciones. 2: perfecto, alerts pipeline integration pending exec entonces no? 3: Vale, diseña todo lo del host, Arch, Artics, Pac-Man y demás. En un MD file, o no requiere nada de documentación o planificación y ejecución de integración? 4: Luego de responder estas tres cuestiones, ¿necesitas alguna pregunta más? O ya puedes materializar los tres ODD y arrancar en paralelo con tres subagentes Gentle AI Worker cada ODD si se puede?"

L2 (decision): ADR-141 is the normative architecture record; multiple instances and multiple users were rejected in its `Considered Options`.

L3 (dependency): annex C depends on annex A for category IDs and feed placement. Annex B is not a blocker, but `security_advisories` is one of the categories A must create.
