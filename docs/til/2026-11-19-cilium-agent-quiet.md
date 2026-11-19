# Cilium agent: la CPU cara es el anillo del monitor, y ninguna alerta de drops la ve

Idea única: cuando `cilium-agent` se come un core sostenido sin que nada
aparezca en rojo, el coste está en **cuánto observa el propio agente**
(monitor aggregation, debug verbose, métricas per-flow de Hubble), no en el
datapath ni en la política. Se apaga bajando la observabilidad del monitor, y
la señal correcta no es `cilium_drop_count_total` sino `events lost` del
NodeMonitor + CPU del proceso.

## Context

2026-11-19, host único al 80% de CPU/RAM. Medición read-only previa
(`odd/tasks/host-pressure-k3d-ci.md` L4, heredada, no re-probada):

- `cilium-agent`: ~88% de un core **sostenido**, PID 8270, 7 restarts con
  `exit=255`, ~364MB RSS.
- `cilium-dbg status`: NodeMonitor `16118866 → 16120449 events lost`
  (+1583 en ~2 min); Hubble `Current/Max Flows: 16383/16383 (100.00%)`,
  `Flows/s: 16279`.
- Origen de los flows: `instance-manager` de Longhorn ↔ host (~5k/s) más el
  relay (~7.5k/10s) — follow-up aparte, no se tocó storage.
- Config estática que lo explicaba
  (`infrastructure/controllers/core/networking/cilium/base/helm-release.yaml`,
  números de línea del árbol ya corregido): `bpf.monitorAggregation: "none"`
  (:204), `events drop/policyVerdict/trace: true` (:206-212),
  `debug.enabled: true` + `debug.verbose: "datapath"` (:214-221),
  `hubble.metrics.enabled` con `flow` (:345-350), agente con
  `requests.cpu: 100m` y `limits.cpu: 4000m` (:48-54).

## Surprise

1. **Todo el cuadro de alertas estaba verde.** `cilium-rules.yaml` cubre
   `up` (down), `cilium_bpf_map_pressure > 0.85`, `rate(cilium_drop_count_total) > 20`
   y endpoints sin gestionar — y ninguna de esas cuatro mide CPU. Un agente
   que descarta **eventos de monitor** no descarta **paquetes**: el síntoma
   vivía entre las reglas, en el único proceso del datapath que saturó.
2. **`monitorAggregation: "none"` es una decisión de coste, no un default
   inocente.** Con `none` cada paquete genera un evento de monitor hacia el
   ring buffer de userspace; con `medium` se muestrea. `monitorInterval: "2s"`
   era inerte justamente porque el intervalo sólo aplica con agregación
   encendida — dos claves que se leen como configuración y son un solo knob.
3. **`debug.enabled: true` y `debug.verbose` cuestan por separado.** Dejar
   `verbose: "datapath"` detrás de `enabled: false` deja el arma cargada a un
   edit de distancia; se borró el selector, no se apagó el interruptor.
4. **`flow` en `hubble.metrics` no lo leía nadie.** `rg` sobre todo el repo:
   cero referencias a `hubble_flows_processed`. Era cardinalidad per-flow de
   un cluster a 15-16k flows/s pagada por si acaso. `drop` **sí** se queda:
   `HubbleFlowsLostHigh` (`cilium-rules.yaml`) mide `hubble_drop_total`, y
   quitarlo habría cegado la alerta que encontró esto.
5. **El DaemonSet no lleva checksum del ConfigMap**
   (`docs/til/2026-11-15-cilium-config-needs-agent-restart.md`): el proceso
   vivo puede correr la config anterior al YAML. Cualquier comparación
   antes/después tiene que confirmar el restart, o mide el pasado.

## What to do next time

- Ante "el agente come un core": primero `cilium-dbg status` (¿`events lost`
  creciendo?) y `cilium-dbg config --all | grep -Ei 'monitor-aggregation|debug-verbose'`
  — lee la config **efectiva**, no el YAML.
- Orden de las palancas, de más barata a más cara: `monitorAggregation`
  `none → medium` (`low` si sigue alto), borrar `debug.verbose`,
  sacar `flow` de `hubble.metrics`, subir el intervalo de scrape. Nunca
  apagar `drop`: es la alerta, no el ruido.
- Medir con `events lost` delta + `pidstat -p <pid> 1 60` antes/después; un
  `cilium-dbg monitor --type drop` vacío NO es salud (aquel que sólo mira
  drops concluye "sano" con el ring al 100%).
- La alerta que faltaba ya existe: `CiliumAgentCpuSaturated`
  (`infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/cilium-rules.yaml:46`,
  `sum(rate(process_cpu_seconds_total{job="cilium-agent"}[5m])) > 0.8` durante
  10m). Es sobre el proceso y no sobre el pod: `process_cpu_seconds_total`
  viene del mismo VMPodScrape que las reglas `cilium_*` y no depende del
  nombre del pod, que cambia en cada rollout.
- El coste medido es del host, no del namespace: si Longhorn sigue generando
  ~5k flows/s, el anillo vuelve a llenarse con cualquier `monitorAggregation`.
  Silenciar el monitor compra margen, no elimina la fuente.

## Correction (same day, post-merge live check)

La alerta `CiliumAgentCpuSaturated` se revirtió (`fix/cilium-blind-alert`):
`curl <node>:9962/metrics` trae 201KB sin ni una línea `process_*` ni `go_*`
— el collector de proceso viene deshabilitado en el payload del agente, así
que la regla era ciega por construcción (vector vacío = nunca dispara).
Tampoco hay contador de `events lost` ni de buffer lleno en `:9962` ni en
`:9965` (`hubble_drop_total` mide verdicts de política, que en un baseline
default-deny son trabajo normal, no saturación). Lección agregada: probar la
existencia de la métrica en el payload live ANTES de mergear la alerta, no
después. Los knobs (`medium`, sin `debug.verbose`, sin `flow`) quedan — eran
y siguen siendo el fix real.
