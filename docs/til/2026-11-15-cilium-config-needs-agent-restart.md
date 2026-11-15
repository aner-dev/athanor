# Cilium: un cambio de config no reinicia el agente (y por eso todo experimento parece inerte)

**Qué creíamos:** cambiar el `ConfigMap cilium-config` (por valores de chart, un
postRenderer o un `kubectl patch`) cambia el comportamiento del datapath cuando
Flux aplica.

**Qué es en realidad:** el DaemonSet de Cilium **no lleva checksum del
ConfigMap** en su pod template, así que un cambio de config **no rolea nada**.
`kubectl -n kube-system rollout status ds/cilium` responde *successfully rolled
out* aunque el proceso siga con la config vieja — es literal: no había nada que
rolear. El agente lee `/tmp/cilium/config-map` al arrancar.

**Cómo darse cuenta en 20 segundos** (el chequeo que hay que hacer siempre):

```sh
kubectl -n kube-system get pods -l k8s-app=cilium \
  -o custom-columns='NAME:.metadata.name,START:.status.startTime' --no-headers
kubectl -n kube-system get cm cilium-config -o jsonpath='{.metadata.resourceVersion}'
```

Si el `startTime` del pod es anterior al último cambio del ConfigMap, **el agente
nunca leyó el cambio**. Después del `rollout restart`, confirmar el efecto en el
binario, no en el YAML: `cilium-dbg config --all` (p. ej. `EnableBPFTProxy`,
`BPFSocketLBHostnsOnly`) y `cilium-dbg status --verbose` (p. ej.
`Socket LB Coverage`).

**Por qué importa en este repo:** tres intentos consecutivos de arreglar el
hand-off pod→proxy L7 parecieron no-ops por esto (`#469`, `#487`, `#491`), y
cuando por fin se reinició el agente el síntoma siguió igual — o sea el costo fue
doble: primero medir mal, después descubrir que el valor tampoco era el fix.
Detalle completo en `docs/research/postmortem-2026-11-15-datapath-handoff.md` §4b.

**La regla que queda:** un valor de chart no está probado hasta que aparece en el
ConfigMap **renderizado** *y* el agente reinició. Los gates de schema y el
`validate-kustomize` no ven ninguna de las dos cosas.

**Corroborado en un segundo entorno (2026-11-15).** El lane de validación k3d
llegó al mismo muro por su cuenta: en un cluster descartable las mediciones
también salían "inertes" hasta hacer `kubectl rollout restart ds/cilium` a mano,
y ahora sabe por qué hacía falta. Dos entornos distintos, mismo síntoma: no es un
accidente de este cluster, es cómo se comporta el chart.
