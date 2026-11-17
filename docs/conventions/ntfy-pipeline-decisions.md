# ntfy pipeline decisions (living log)

Log progresivo de decisiones sobre el pipeline de alertas ntfy: qué se alerta,
dónde se decide y por qué. Cada entrada lleva fecha, contexto y consecuencias.
Lo rotativo (precios, pins, cuotas) no vive acá — solo decisiones y contratos.

## D1 (2026-11-09): completitud T3 del shadow router → pipeline del cluster con dashboard

Contexto: el shadow router necesita 50/50 pares decisión↔acción para su gate
promote-vs-drop (odd/tasks/jev-shadow-router.md T3, en la rama `feat/jev` —
nunca mergeado a `forgejo/main`, así que ningún path de este árbol lo resuelve;
progreso 9/50). Se quiere
un ping ntfy ("abrí sesión en feat/jev, la data está completa") más visibilidad
del progreso. ODD: `odd/tasks/jev-shadow-complete-watch.md`.

Decisión: **pipeline del cluster con dashboard**, no cron directo a ntfy.

- La data nace en el host (`~/.local/share/jev-shadow/*.jsonl`, fuera del repo
  y fuera del cluster), así que **un productor host es obligatorio en ambos
  diseños**. La elección real es dónde viven conteo y umbral.
- El dashboard paga su costo (~3×: productor + panel + regla) con la **curva de
  pareo**: la velocidad de colección dice si la invocación manual alcanza o si
  hace falta el hook auto-consult. El ping final solo dice "llegó".
- Contrato a respetar (`docs/conventions/llm-usage-tracking.md` §6): el productor
  empuja por `POST .../api/v1/import` (línea JSON VictoriaMetrics) o remote-write;
  el write path no lleva credencial; nombres/labels/unidades estables (cambiarlos
  es breaking). Métricas nuevas: `jev_shadow_pairs_total` (gauge),
  `jev_shadow_last_push_timestamp_seconds` (gauge, liveness, espejo de
  `llm_usage_last_sync_timestamp_seconds`).
- Regla: copiar `infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/llm-usage-rules.yaml`
  (grupo `observability`, intervalo 30s); registrar en el `kustomization.yaml`
  de rules con label `athanor.io/rule: "true"`. El topic **no** va en annotations:
  lo decide el routing del alerts-manager por `alertgroup` (default `ntfy-system`;
  `apps` → `ntfy-services`).
- Dashboard: panel nuevo en `apps/observability/grafana/base/helm-release.yaml`
  (`dashboards.default`, JSON inline opaco — **sin validador**: kubeconform lo ve
  como string; un JSON roto solo explota en Grafana al arrancar. Riesgo declarado).

Distinción vs `watcher-scripts.md` (split host/cluster): esa norma manda los
watchers de **salud del cluster** a sink externo porque el cluster observado no
puede ser su propio alertador confiable. Este caso es **telemetría de progreso
host→cluster** (el productor empuja, el cluster solo expone y evalúa), mismo
patrón que los colectores `llm-usage` — no es un watcher de salud, no aplica
el sink externo.

Regla de conteo "par" (decisión del coordinador, 2026-11-09; el repo no la
especificaba): par = `prompt_hash` idéntico (sha256 hex, `jev_consult.py`)
en 1 línea de decisión con `decision ∈ {easy,hard}` + 1 línea de acción.
Excluidos del conteo: orphans (sin contraparte), `decision: null`
(post-429/504/timeout/circuit — incluyen bursts `http_status: 0` sin red),
keys extra ignoradas (`note`), valor `hard` en campo de modelo actuante =
no-comparable. Sin timestamp en la línea de decisión: dedupe por orden de archivo.

Abierto (para T3 del shadow, no para este ODD): si los nulls/orphans cuentan
para el gate adversarial — lo decide jev-shadow-router.md T3 (rama `feat/jev`, fuera de `forgejo/main`).

## Formato de futuras entradas

`## Dn (fecha): <título>` + Contexto / Decisión (bullets con paths) /
Consecuencias / Abierto. Una entrada por decisión, nunca reescribir las viejas.
