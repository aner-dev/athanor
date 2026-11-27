# Longhorn Retain no hace GC: el teardown es manual y en orden

Regla: con `reclaimPolicy: Retain`, borrar el PVC no borra nada útil — el PV queda `Released` y el Volume CR queda `detached` para siempre, con sus snapshots colgando. El teardown completo es: delete PVC → delete PV → delete snapshots → delete volume CR, y verificar cero en las 6 clases (`pvc`, `pv`, `volumes.longhorn.io`, `snapshots.longhorn.io`, `recurringjobs`, `volumesnapshotcontents`).

Dos detalles que muerden: `kubectl delete` por defecto se queda esperando finalizers de Longhorn hasta el timeout — reintentar con `--wait=false --timeout=30s` y re-verificar. Y el orden importa: los snapshots primero, los volúmenes después.

Evidencia (2026-11-18, `test/longhorn-chaos`): 3 PVCs de 1 GiB + 3 snapshots + 1 job descartables; tras borrar el namespace quedaron 3 PV Released + 3 volúmenes + 3 snapshots; teardown manual en orden → FINAL ZERO en las 6 clases. Sin este paso, cada loop de pruebas deja orphans que el censo (ADR-131 §6) confunde con volúmenes reales.
