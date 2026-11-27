# pilot/tui-harness-lab — degradation awareness sin tocar el harness

Status: Active. Evaluation question: ¿Puede un developer sin Rust tener awareness
de degradación automática (rate-limit → fallback local) mediante event-schema +
extensión, implementado por agentes, sin tocar el harness? Kill criteria por tier
en T4. Commits en esta lane como `docs:` (tipo `pilot/`, label `type:docs`).

## Specs

- S1 (event sink, agnóstico): UN sink JSONL para eventos de degradación,
  `$XDG_STATE_HOME/agent-events/degradation.jsonl`, schema
  `{ts, producer, from, to, reason, latency_ms, exit}`. Productores (fetch, jev,
  futuros) emiten el mismo schema; el renderer no cambia por productor.
- S2 (emisión en downgrade exitoso): todo downgrade automático exitoso emite UNA
  línea al sink + UNA línea legible a stderr (patrón `jev: …`, p. ej.
  `fetch: downgrade L4->L3 (429, …)`). Hoy `fetch.sh` solo grita en `exhausted`
  total; el switch exitoso es silencioso — ese es el bug.
- S3 (hook points repo-side): helper `scripts/fetch-events.sh` + emisión en
  `fetch.sh` / `fetch-smart.sh` (guards `guard_budget`/`guard_calls`, paths
  L0/L3) + regla en `fetch-strategy/SKILL.md` nombrando el sink (cierra el
  "log the event" sin sink).
- S4 (security plan): eventos con hashes/largos, NUNCA prompt text, PII,
  secretos ni key material. Sink append-only, dir mode 700. Tests con
  `no-prompt-leak` obligatorio. Sin ntfy por evento (solo agregado Tier 3,
  fuera de este pilot).
- S5 (delivery): commits GPG-signed + `Signed-off-by`, base-integrity PASS,
  PR con template, CI verde. Freno antes del merge (token `mergeá`) y del
  retire (token `limpia`). Límite honesto: los 429 de Exa pasan en
  `pi-web-access` (fuera del repo); Tier 1 cubre switches repo-side.

## Tasks

- T1 (parent): tracker como commit #1 — done con este archivo.
- T2 (worker): implementar Tier 1 (S1–S4): helper + hooks + regla skill + tests.
- T3 (parent): spot-check, commit firmado, push, PR, CI watch.
- T4 (pending tokens): merge → post-merge testing → retire. Kill criteria:
  si la suscripción a tool-results no es viable, Tier 2-Exa se mata y queda
  repo-side; si el sink no lo adopta ningún productor en 1 sesión, se mata el
  pilot.
- T5 (worker): Tier 2 — extensión `extensions/degradation-status.ts` (source en
  repo; copia instalada en `~/.pi/agent/extensions/`): poll del sink cada 5s →
  `setStatus` + `notify` throttled (1/5min por reason) + observer read-only de
  `tool_execution_end` para `web_search` (kill criterion Tier 2-Exa: RESUELTO —
  el evento existe y observa toda llamada finalizada).
- T6 (worker): Tier 3a — feedback de USO del stack local (hoy invisible: solo
  se ve si el agente corre `scripts/fetch.sh` por bash). `pi.registerTool`
  `fetch_local` con schema JSON plano (sin typebox, para que la suite siga
  importando el `.ts` offline), `spawn` con array de args (nunca shell string),
  salida acotada (~8KB), mapeo exit 0/1/2 a contenido, y error claro si
  `scripts/fetch.sh` no existe en el cwd. Observer de bash para
  `scripts/fetch(-smart)?.sh` que pinta footer (`fetch: L3 hit, 20 results,
  1.9s`) desde la última entrada de `calls.log` — nunca notify por uso.

## Log

- L1 (usuario, verbatim): "Preferiría que sea más ambicioso, agnóstico y
  abarcativo el ODD. Es decir ¿Cómo es que los developers pueden setupar y
  crear proyectos PUI fácilmente y con agente programming? No soy software
  engineering, así que no me voy a poner a codear Rust low level para el TUI.
  Pero no es algo que puede ser sencillamente delegado con agentes. He integrado
  un Gentle Shell. Por ejemplo, lee el containers fetch stack, que creo que
  tiene ahora otro nombre como Nuihara. O algo así. Y específicamente ese
  proyecto apunta a ser un reemplazo local y optimizado para cuando los agentes
  llegan al rate limit de la API de Exa Web Search AI Web Search. Pero sería
  muchísimo más óptimo recibir un mensaje en la TUI de Gentle Shell o incluso o
  al menos una notificación en Notify o algún feedback visual sobre cuando ese
  rate limit pasa y cuando switché a containers stack que es mi Podman Local
  Engine. Muchas veces simplemente la gente me avisa que el worker rate limiteó
  exa web search. Pero ahí tendría que switchar a containers fetch stack,
  mencionármelo, hacerme aware de eso en la TUI y seguir usándolo. Que opinas
  de esto, analizar todo el code y dame la recomendación final."
- L2 (decisiones): event bus agnóstico en 3 tiers (repo / extensión / ntfy
  agregado solo, sin fork Rust, sin ntfy por evento; "Nuihara" no existe en repo,
  host ni Engram — se instrumenta el stack real CRW+SearXng. Pregunta de
  evaluación fijada en header.
- L3 (Tier 2 kickoff): `tool_execution_end` confirma observabilidad total de
  calls finalizadas (extensions.md:369) → Tier 2-Exa viable sin tocar el
  harness. Node v22.23.5 en el host para probar la extensión.
- L4 (T6 kickoff): el feedback de USO se resuelve con tool nativa (el agente
puede elegirla) + el renderer del sink ya probado. Se descarta la observadora
pura por heurística y porque no habilita routing. Schema JSON plano en la tool
para no romper la importabilidad offline. Notify nunca por uso: footer.
