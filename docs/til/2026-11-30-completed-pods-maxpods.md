# Pod `Unknown` viejo = fantasma (borrar); `Too many pods` = podar Completed

Regla: en single-node (110 pods allocatable), dos conteos mandan. (1) Pod `Unknown` con 0 restarts y 20h+ es un fantasma del apagado que kubelet no va a reconciliar: se borra y el controller recrea (Deployment/StatefulSet/CNPG). (2) `FailedScheduling: Too many pods` con el total por encima de 110 es presión por cadáveres: los `Completed` (snapshots, backups, jobs viejos) cuentan contra maxPods; `kubectl delete pod -A --field-selector=status.phase==Succeeded` antes de culpar al scheduler.

Evidencia (2026-11-30, post-reboot): 192 pods vs 110 allocatable (41 `Completed` solo en `longhorn-system`); tras el prune → 121 y `personal-site` volvió a schedularse. `forgejo-db-1` y `forgejo-forgejo-*` en `Unknown` 22-23h, 0 restarts, sin IP: `delete` → recreados sanos (el segundo lo recreó solo el Deployment al detectar el fantasma). Excepción honesta: `instance-manager` salió de `Unknown` solo cuando el CSI volvió — si el resto del plano sigue caído, el fantasma puede ser síntoma, no causa.

Verificación: `kubectl get pods -A --no-headers | wc -l` contra el allocatable (`kubectl describe node | grep pods:`) + `... | awk '$4=="Completed"' | wc -l` en cero tras el prune.
