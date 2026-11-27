# Longhorn: la label no protege, el firing sí (job antes que label)

Regla: en Longhorn, etiquetar un volumen (`recurring-job-group.longhorn.io/<grupo>=enabled`) sin un RecurringJob vivo en ese grupo es inerte; y un job sin volúmenes miembros es silencio agendado. Orden obligatorio: job (merge + reconcile) → label → read-back → firing. La verificación es el snapshot listado tras el cron, nunca la label.

Evidencia (2026-11-18, `fix/longhorn`): 46 volúmenes (42 solo `default`), 38 jobs / 19 grupos / cero en `default`, snapshots=4, backups=1. ADR-131 (`docs/adr/131-longhorn-lifecycle-classes.md`) + 4 class jobs (`infrastructure/controllers/core/storage/longhorn/base/storage/class-recurring-jobs.yaml`) + 18 labels live verificados por read-back (6 irreplaceable, 3 irreplaceable-local, 9 renewable). Los labels quedaron inertes hasta el merge porque los jobs aún no estaban reconciliados. Primer pase 16/18 por 2 UUIDs mal copiados a mano — corregidos re-resolviendo contra `kubectl get pvc` (Bound confirma): nunca copiar UUIDs, siempre `kubectl get pvc <claim> -n <ns> -o jsonpath='{.spec.volumeName}'`.

Verificación del firing (post-merge, tras las 03:10): `kubectl get snapshots.longhorn.io -n longhorn-system` debe listar un snapshot `readyToUse: true` por cada volumen `irreplaceable*` y `renewable`; y del primer domingo, un objeto S3 por cada `irreplaceable` no `local`.
