---
name: alerts-pipeline
description: "Trigger: nueva alerta, dashboard de telemetría, regla VMRule, topic ntfy, productor host→cluster, progreso de colección. End-to-end del pipeline de alertas: producir, pushear, dashboardear, reglar, rutear, topiquear."
license: Apache-2.0
metadata:
  author: aner
  version: "0.1.0"
  status: experimental
  tags: "alerts,ntfy,victoriametrics,vmrule,grafana,observability"
  adr: "029,071"
---

# Alerts Pipeline (produce → push → dashboard → rule → route → topic)

End-to-end del pipeline de alertas del homelab, curado del delivery del
watcher de completitud T3 (PR #340, `odd/tasks/jev-shadow-complete-watch.md`).
Lee esta skill antes de agregar CUALQUIER alerta, dashboard, métrica o topic.

## 0. Decisión previa: ¿hace falta algo nuevo?

- **Topic nuevo: casi nunca.** Regla canónica (`docs/conventions/ntfy-topics-and-auth.md`
  §1): un topic por consumer class, nunca por alerta. Los 4 fijos:
  `athanor-critical` (severity critical), `athanor-system` (infra/sec/net/storage),
  `athanor-services` (apps), `athanor-flux` (reconciliación). La severidad va en
  la URL (`?priority=&tags=&title=`), nunca en el nombre. Si tu alerta cabe en
  una clase existente (casi siempre), NO crees topic: elegí `alertgroup` y el
  routing decide (ver §4).
- **`ntfy ls topics` literal no existe.** ntfy no tiene API de inventario: un
  topic materializa al primer publish (misma razón por la que la convención no
  tiene "paso crear"). Para listar lo canónico: `mise run ntfy:topics`
  (lista normativa + usos en el repo, sin contacto server).

## 1. El loop (stage → dueño → contrato)

| Stage | Dónde vive | Contrato |
|---|---|---|
| Producir (host) | `~/bin/*.sh` (dueño: sysadmin; precedente `sync-*.sh`) + cron | Solo hashes/conteos; jamás prompt text ni secretos; log a `~/.local/state/` |
| Pushear | `POST <vm>/api/v1/import` (línea JSON VM) o remote-write | Sin credencial en el write path; nombres/labels/unidades estables (breaking si cambian). `docs/conventions/llm-usage-tracking.md` §6 + errata de reachability §8 |
| Dashboard | `apps/observability/grafana/base/helm-release.yaml` (`dashboards.default.<key>.json`, string inline) | Copiar patrón clave `llm-usage` (uid propio, schemaVersion 39, templating `datasource`). **JSON opaco**: validar con doble-parse (ver §5) |
| Regla | `infrastructure/.../observability/rules/<name>-rules.yaml` + registro en lista RULES del `kustomization.yaml` | Copiar `llm-usage-rules.yaml`; `athanor.io/rule: "true"`; nombres únicos repo-wide; `scripts/check-vmrules.sh` debe dar 0 NEW |
| Route → topic | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml` (routes por `alertgroup`/`severity`) | El topic NO va en annotations. `observability` → default `ntfy-system`; `apps` → `ntfy-services`; `critical` → `ntfy-critical` |
| Phone | usuario `phone`, `ro`, token CLI out-of-band (nunca en git) | Convención §3/§5 para rotación y re-issue triggers |
| Agent reader | usuario `agent-reader`, `ro` en los cuatro topics de alerta, token en el plano host de OpenBao (`secret/data/host/agent/ntfy-reader`, nunca en git) | Report-only: lee y propone, jamás actúa. Receta y contrato de salida: `docs/guides/agent-ntfy-reader.md` |

## 2. Split host/cluster (límite que más se viola)

- La data nace en el host → **un productor host es obligatorio siempre**. La
  elección es solo dónde viven conteo y umbral. Dashboard justificado solo si
  aporta curva de progreso, no por el ping solo (`docs/conventions/ntfy-pipeline-decisions.md` D1).
- Watchers de **salud del cluster** → sink externo (`watcher-scripts.md`); esto
  NO aplica a telemetría de progreso host→cluster (patrón `llm-usage`). No
  mezclar: si tu watcher vigila al cluster que lo corre, va afuera.
- Productor host aprobado va en `~/bin/` (precedente colectores) o
  `~/sysadmin/scripts/`; `scripts/` + mise de este repo es la incubadora
  (`watcher-scripts.md` placement). Registrar cron con log a `~/.local/state/`.
- **Si el estado ya existe en el nodo** (un cron host-plane con su state dir), el
  camino más barato es **no agregar productor**: que el que ya escribe el estado
  escriba también un `.prom`, y node-exporter lo recolecte con
  `--collector.textfile.directory=/host/root/<dir>` (el `hostRootFsMount` ya está
  montado ⇒ cero volumen, capability o credencial nueva; el proceso corre como
  uid 65534 ⇒ dir traversable y artefacto `0644`). Precedente:
  `scripts/cilium-pre-mangle-guard.sh`,
  `odd/tasks/host-plane-guard-observability.md`, contrato en
  `docs/conventions/scrape-contract.md` §6. Esto NO reemplaza al productor host
  de telemetría de progreso: aplica a estado **propio del host** que el cluster
  solo necesita leer.

## 3. Reachability host→cluster (lo medido, no lo asumido)

- El host **NO tiene DNS cluster** (`.svc.cluster.local` no resuelve; medido
  2026-11-09: `getent` 2, curl 6). SÍ rutea a ClusterIPs (200 al IP directo).
- Patrón: resolver vía kubectl en runtime con override env, fallback al nombre
  DNS. Precedente: `~/bin/jev-shadow-push.sh` (`JEV_VM_IMPORT` + `kubectl get
  svc … -o jsonpath`). Ver errata en `llm-usage-tracking.md` §8.

## 4. Validación (correr siempre, en este orden)

```sh
mise exec -- bash scripts/validate-kustomize.sh <areas>     # L2 render
mise exec -- bash scripts/validate-kubeconform.sh <areas>   # L3 strict
mise exec -- bash scripts/check-vmrules.sh                  # GATE: 0 NEW
# Dashboard JSON (único check de sintaxis; kubeconform lo ve como string):
yq -o=json '.spec.values.dashboards.default' <helm-release> | python3 -c \
 "import json,sys; [json.loads(v['json']) for v in json.load(sys.stdin).values()]; print('dashboards ok')"
```

## 5. PR lane (depende de versión — verificar antes de asumir)

- `tea` + login `local` NO tiene `write:repository` (abrir PR falla). Lane
  vigente en main nuevo: `mise run gt:agent -- pr create …` (gitea/cli, credencial
  OpenBao, sin keyring). En ramas viejas sin la lane, el PR lo abre el humano.
  Detalle: skill `tea-pr-workflow` + `odd/tasks/forgejo-token-broker.md`
  (matriz de scopes; el agente jamás se auto-otorga scopes).

## 6. Gotchas curados (los que ya costaron turnos)

- **Un directorio textfile es un namespace compartido con blast radius de scrape
  completo**: otro `.prom` con el mismo nombre de métrica y `# HELP` distinto (o
  sin `# HELP`) hace que client_golang rechace **todo el gather** — el endpoint
  responde 200 y desaparecen todas las series del collector. Artefacto en
  subdirectorio propio cuando el dir no es exclusivo. Y por eso `absent()` no es
  ceremonia: con cero series, ninguna regla de staleness puede disparar.
- **Un `for:` no se valida leyendo el YAML**: la única prueba es ver
  `pending` → `firing` → resolved con una serie sintética marcada (`sim="true"`)
  y después retirarla.

1. Serie intermitente (push por cron): usar `last_over_time(m[2h])`, no valor
   instantáneo; staleness sin `absent()` no dispara si la serie nunca existió.
2. Base remota: `git fetch forgejo` puede fallar desde el entorno agente (sin
   SSH) — el tip local puede mentir; el humano verifica con su fetch.
3. Colisión de dashboards: dos claves nuevas tras el mismo bloque colisionan en
   cherry-pick — conservar ambas, uids únicos, re-parsear.
4. Contar ingenuamente infla: bursts post-429 loguean `http_status: 0` sin red;
   definir "par/completo" con exclusiones antes de pushear (precedente: D1).
5. Commits sin trailer sign-off: precedente aceptado (#337); no reescribir
   historia con `reset --hard` para cosmética (bloqueado por policy).
6. **`alertgroup` a nivel de grupo no rutea**: vmalert inyecta su propio
   `alertgroup: <group-name>` y el label que pongas en `spec.groups[].labels`
   llega a la alerta como **`exported_alertgroup`**. Las rutas de
   `alerts-manager-ntfy.yaml` matchean `alertgroup`, así que una alerta así cae
   en **`blackhole`**. Lo mismo con un `alertgroup` por-regla: esa key es de
   vmalert. Medido 2026-11-11 (`envoy-upstream-rules.yaml:36-43`) y re-medido
   2026-11-13 probando la entrega: la regla de prueba terminó en `blackhole`
   hasta que cambió a `severity: critical` (ruta 1, que matchea antes). Para
   probar entrega de verdad: `severity: critical` o el label `namespace`
   por-alerta; y el veredicto se lee en `Alertmanager /api/v2/alerts`
   (`receivers`), no en un timeout.


## Output Contract

Devolver: stages tocados con path:line, resultado de los 4 checks (0 NEW en
vmrules), qué NO se creó (topic/metric names si aplican) y el próximo gate
(CI pr-gate / lane k3d si toca CNP-red-Flx / review en sesión fresca).
