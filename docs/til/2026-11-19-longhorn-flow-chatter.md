# Longhorn chatter is the iSCSI data path, not a tunable

## Context

`hubble observe` 10s: `instance-manager→reserved:host` 25k flujos + reversa
25k (~5k/s), más `hubble-relay→host` 7.5k. Ese volumen llena el buffer Hubble
16383/16383 y alimenta el flood de eventos del agente (slice cilium aparte).

## Surprise

No hay ningún knob de instance-manager en el repo: el chart
`infrastructure/controllers/core/storage/longhorn/base/helm-release.yaml`
(1.12.0) no tiene bloque `instanceManager`/probe/interval; los scrapes son
solo `longhorn-manager` cada 30s (y la CCNP ni deja scrapear al
instance-manager); `pollInterval` es 300s; recurring jobs son diarios. El
patrón simétrico (ACK/PSH, puerto efímero de un lado) es el data path iSCSI
hacia el host (`cnp.yaml` lo deja abierto a propósito: egress `toEntities:
host` sin `toPorts`, ingress `:3260`), con ~11 volúmenes attached en este
nodo. Bajo `monitorAggregation: none`, ~1.2k pps de storage se vuelven ~2.5k+
records/s por lado. No hay nada que sintonizar del lado Longhorn: la única
palanca real es la agregación de eventos de Cilium.

## What to do next time

Discriminadores baratos: pod `-e` vs `-r` (`kubectl -n longhorn-system get
pods -l longhorn.io/component=instance-manager`), histograma de puertos del
`hubble observe` del pod (pocos puertos = data path sano H1; cientos de
efímeros = churn attach/detach H2), `--port 8500` para el polling gRPC H3. Si
H2 confirma (volúmenes `faulted`/huérfanos), el remedio es reparación de
estado live con su propia autorización — no un cambio de values.
