# Guía humana: OCR review en el homelab

La respuesta primero: **ocr es una segunda opinión automática sobre tus PRs, nunca un gate**. No bloquea merges, no despliega nada, no gasta casi nada (~$0.006 cada 10 reviews). Vos seguís dictaminando: cada finding que marques accionable o no alimenta la precisión del piloto.

Esta página es para vos (operador). La mecánica para agentes vive en `.agents/skills/ocr-review/SKILL.md`; el semáforo en `docs/conventions/ocr-review-activation.md`; los números en `docs/audits/OCR_PILOT_MEASUREMENTS.md`.

## Dónde aparece

En cada PR alcanzado por el workflow, un review del usuario **ocr-bot** con el marker `<!-- open-code-review model="glm-5.3-flash" -->`:

- **Comentarios inline** (critical/high/medium): pegados a la línea del diff.
- **Sección summary**: findings `low` (ruteo `OCR_ROUTE_SEVERITY_BELOW=low`) + findings que no se pudieron anclar al diff (**fail-open**: nada se dropea, lo no-anclable queda visible en el summary).
- **Sin review de ocr-bot + run verde**: el PR cayó en verde (docs/tests/mirrors/locks) → skip sin llamada LLM. Lo verificás en el log del run (`ocr review skipped ... No tokens spent.`), no en `gt pr checks` (ese comando misatribuye runs: la verdad es el job `OCR semaforo review (SIGNAL — never blocks)` visto con `fj-ex actions jobs`).

## El semáforo (qué se revisa y con qué profundidad)

| Color | Qué lo dispara | Qué hace ocr |
|---|---|---|
| 🔴 Rojo | `tofu/`, CNP/network-policy, `clusters/`, contrato SOPS, estructura Flux | esfuerzo alto, tu lectura obligatoria |
| 🟡 Amarillo | manifests, values, scripts, workflows | un modelo, esfuerzo bajo |
| 🟢 Verde | docs, tests, `mirrors/`, lockfiles, `odd/` | skip, 0 tokens |

Riesgo manda sobre tamaño: un edit de 5 líneas a una CNP pesa más que mover 400 líneas de docs. Overrides: label `review:deep` (fuerza rojo) o `review:skip` (fuerza verde), y `workflow_dispatch` para corridas manuales. El comando `/ocr` por comentario **está muerto** en este Forgejo (`issue_comment` en `on:` silencia todos los eventos — no re-agregarlo).

## Cómo leer una review (tu parte)

1. **Inline primero**: si hay critical/high, el diff necesita tu ojo antes del merge (el merge no se bloquea solo: bloqueás vos si corresponde).
2. **Summary después**: los low van ahí por diseño, no porque importen menos — un low accionable vale igual para la métrica P.
3. **Review vacía** (`0 findings`): negativo correcto sobre un diff benigno, también es datapoint.
4. **Tu dictamen**: por cada finding, accionable sí/no. Esa es tu única tarea recurrente y es lo que decide si el piloto continúa (`P >= 0.5`, hoy 8/8 confirmado por vos).

## Verlo lindo (workstation, sin cluster)

- `ocr viewer` → panel local en `localhost:5483` con filtros por severidad/categoría (la "cybersecurity feedback panel" es local, no un workload).
- `ocr session export <id>` → HTML autocontenido para compartir/archivar.
- Formato máquina: `ocr review --format json --audience agent` (eso consumen los agentes, nunca el viewer).

## Qué cambia en tu workflow

- **Antes**: GGA pre-commit como única capa + tu ojo en el PR.
- **Ahora**: GGA sigue igual (capa barata, siempre); ocr agrega la segunda opinión cara-bien-aimada solo donde el semáforo dice. No cambia cómo mergeás, no cambia CI como gate, no agrega workloads al cluster (un label de runner + un digest + un workflow por repo).
- **Costos**: van a tu llave OpenCode Go (ruido: centavos por mes a este volumen). Lo único con calendario sos vos: **rotación del PAT de ocr-bot cada 90 días** + convergencia del secreto.
- **Cuándo ignorar**: findings sobre código que el diff no toca (ancla vieja), estilo fuera del diff, y cualquier cosa en un PR verde (no debería haber review: si la hay, es bug del pipeline, avisame).

## Números del piloto (N=10, 2026-11-28)

P=1.0 (8/8 accionables, confirmado por vos), latencia p95 ≈ 50s de LLM + cola del runner de 2 slots (la cola manda, no el modelo), ~$0.006 reales por 10 reviews, mantenimiento proyectado 1–2 h/mo. GATE-or-kill (T3) decidido: keep SIGNAL, con revisión cada 30 días
(mínimo 5 datapoints nuevos o rueda al mes siguiente). Lo dispara
cualquiera con `mise run ocr:status`.

## Preguntas que ya resolvimos

- **¿Ruteo o censura?** Ruteo: probado con 3 lows sembrados (0 inline, 3 en summary) y con un medium no-anclable que igual quedó visible.
- **¿El modelo cita nuestra doctrina?** Sí: una review citó el TIL del false-clean, AGENTS.md y `kinds/cluster.md` sin que nadie se lo pida.
- **¿Rojo sin findings?** Pasa (diff solo-`.md` en path rojo): el clasificador dice rojo pero ocr no tiene qué revisar. Registrado como matiz, no como falla.

## "Che, ¿cómo va OCR?" (sin teléfono)

Cualquier agente responde con `mise run ocr:status`: heartbeat del watcher,
reviews vivas de ocr-bot en PRs abiertos y findings pendientes de tu
dictamen. Fuente de verdad: la workstation (state + Forgejo en vivo). El
push a ntfy es redundante; ningún agente lo necesita para responder. El
carril lector del broker (`mise run ntfy:agent -- poll`, identidad
`agent-reader`) ve los 4 tópicos internos, pero ocr pushea a un tópico
externo — por eso el estado vive acá y no en ntfy interno.
