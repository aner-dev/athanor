---
tags: [RSS]
---

# Longhorn: en single-node no hagas drain ni esperes detach pre-stop

Regla: en un clúster de un solo nodo, `kubectl drain` no puede evacuar a ningún lado. Cualquier PDB con `minAvailable>=1` o `maxUnavailable>=1` (`blocky`, `instance-manager`, `csi-attacher`…) bloquea la evicción para siempre y el drain quema su timeout global (medido: 3 min). Y esperar a que los volúmenes Longhorn pasen a `detached` **antes** de parar k3s es imposible: ningún pod se fue, así que siguen attachados. En single-node el detach ocurre al parar k3s (paso 4), y se verifica post-boot, no antes.

Evidencia (2026-11-20, reboot de prueba): primer intento con `--drain` → 3 min de PDB loop → `STOPPED (host still up)`; segundo intento → detach-wait de 180 s sobre 29 volúmenes → `STOPPED (host still up)`; tercer intento con el fix (skip eviction + skip detach-wait) → pasos 1-3 limpios, stop de k3s manual tomó 3m6s, reboot → nodo `Ready`, 29 volúmenes `attached healthy`, **cero volúmenes reales faulted** tras el reinicio. El único `faulted` es `pvc-2ac3eeb9…`, un orphan `Released` de `geocode/nominatim` que ya estaba mal antes.

Qué hacer: `scripts/safe-poweroff.sh --drain --execute` en single-node debe omitir evicción y detach-wait; dejar el cordón (se deshace con `kubectl uncordon` post-boot); verificar con `faulted=0` y snapshots intactos. Guardar el baseline de comparación en `$HOME` o en el repo, nunca en `/tmp` (se limpia con el reboot). Regla normativa: [host-shutdown-standard](../conventions/host-shutdown-standard.md).

## Operator's words

[ ]
