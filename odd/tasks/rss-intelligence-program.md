# RSS intelligence program — ADR, host inventory and three ODDs

Status: Active. Base forgejo/main at branch creation (`docs/rss-intelligence-plan`).
Risk: item 2 (security advisory classification) for the program as a whole; this document is planning only.

## Specs

S1. "ok, crea ADR de miniflux sobre esta decision de 1 usuario-etc. Y obviamente poner el por qué no en el rational. Tenemos que saber por qué rechazamos otras implementaciones."
S2. "perfecto, alerts pipeline integration pending exec entonces no?"
S3. "Vale, diseña todo lo del host, Arch, Artics, Pac-Man y demás. En un MD file, o no requiere nada de documentación o planificación y ejecución de integración?"
S4. "Luego de responder estas tres cuestiones, ¿necesitas alguna pregunta más? O ya puedes materializar los tres ODD y arrancar en paralelo con tres subagentes Gentle AI Worker cada ODD si se puede?"
S5. "no quiero hacer múltiples instancias de mini flux per domain pero quizá múltiples usuarios es mejor que diferentes categorías en un usuario no pero o sea me gustaría analizar y saber cuál es la opción de la decisión arquitectural que tiene más potencial a largo plazo en cuanto a resilience maintenance y valor funcional cuál es la que me va a proveer el mayor valor funcional"
S6. "estoy en artix linux y voy a usar arch linux así que vamos a usar pacman"
S7. "repo homelab."
S8. "analizar deply el alerts pipeline standard y fíjate si necesitamos crear una nueva política antify o no lo que conllevaría un ADR y cambio arquitectural"

## Tasks

T1 [x] S1, S5 — Author ADR-141 for one Miniflux user with domain categories and hidden non-default domains; include rejected alternatives and atomic INDEX update.
T2 [x] S2, S8 — Record the alerts/ntfy decision: reuse existing topics, no new ADR unless the agent gets a standing publisher identity.
T3 [x] S3, S6 — Author the host/Arch/Artix/pacman security inventory design document.
T4 [x] S4 — Materialize three ODD annexes: RSS foundation, security advisory pipeline, domain profiles. Three Gentle AI Workers failed at startup due a model-pattern config error, so the parent completed them inline.
T5 [ ] S1-S8 — Validate ADR/links/docs, commit signed, push and open PR. No implementation of the three ODDs in this slice.

## Log

L1 (user, verbatim): "ok, crea ADR de miniflux sobre esta decision de 1 usuario-etc. Y obviamente poner el por qué no en el rational. Tenemos que saber por qué rechazamos otras implementaciones. 2: perfecto, alerts pipeline integration pending exec entonces no? 3: Vale, diseña todo lo del host, Arch, Artics, Pac-Man y demás. En un MD file, o no requiere nada de documentación o planificación y ejecución de integración? 4: Luego de responder estas tres cuestiones, ¿necesitas alguna pregunta más? O ya puedes materializar los tres ODD y arrancar en paralelo con tres subagentes Gentle AI Worker cada ODD si se puede?"

L2 (previous decisions): three chained ODDs; draft issue/PR autonomy; GitOps declared versions + live host packages; single Miniflux user with domain categories; homelab repo as artifact destination; Arch/Artix with pacman; no multiple Miniflux instances.

L3 (alerts evidence): canonical topics are `athanor-critical`, `athanor-system`, `athanor-services`, `athanor-flux`. Existing class routing already covers security (`athanor-system`) and page-worthy critical (`athanor-critical`). No `athanor-security`/`athanor-cve` topic is justified. Agent publishing is the governance gap: a standing publisher would require an architecture record under ADR-071/ADR-126, so this program keeps publication approved and reuses existing topics.

L4 (host evidence): Arch Linux has official Atom feed `https://security.archlinux.org/advisory/feed.atom`. Artix has no verified dedicated advisory feed; use pacman-native polling (`pacman -Qu`, `checkupdates`) and do not assume Arch package versions map 1:1 to Artix.

L5 (delivery): ADR-141 and its INDEX row were added atomically and `scripts/check-adr.sh --base forgejo/main` passed all 7 checks. Host design landed as `docs/guides/rss-security-host-inventory.md` and was indexed. Three ODD annexes landed under `odd/rss-intelligence/{a-feed-foundation,b-security-advisory-pipeline,c-domain-profiles}.md`; they are child plans of this parent document, not competing live feature docs. Three Gentle AI Workers failed at startup because configured free model patterns did not resolve; the parent authored the annexes inline instead and did not retry the same failing configuration. This slice changes documentation only; the three annexes remain unexecuted.
