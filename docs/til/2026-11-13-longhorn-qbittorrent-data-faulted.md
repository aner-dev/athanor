# Longhorn `faulted` con disco a 1/3 libre: el headroom manda, no el `available`

## Contexto

2026-11-13, post-merge de #440 (Navidrome). Flux verde en `723305df`
(`layer-05-apps True`), pero `helmrelease/navidrome False` —
`Helm install failed: timeout waiting for: [Deployment/media/navidrome
status: 'InProgress']` — y pod `0/1 ContainerCreating` 4h54m. El mismo
síntoma en `qbittorrent Init:0/1` 8h, `slskd` y `soularr` igual: los cuatro
montan `media/qbittorrent-data` y los cuatro quedan Pending con el mismo
evento (verbatim):

`AttachVolume.Attach failed for volume "pvc-bf273f81-e0ec-4dde-ad67-f4e7c58152eb" : rpc error: code = Aborted desc = volume pvc-bf273f81-e0ec-4dde-ad67-f4e7c58152eb is not ready for workloads`

El volumen `pvc-bf273f81-e0ec-4dde-ad67-f4e7c58152eb` (60Gi,
`longhorn-media-retain`) estaba `detached + faulted`, condición
`Scheduled False / ReplicaSchedulingFailure / precheck new replica failed:
insufficient storage`, engine `stopped`, **0 réplicas**. Sin snapshots
Longhorn para ese volumen, sin backups (`backupvolumes` solo trae un volumen
ajeno, `backups.longhorn.io` solo `backup-10cbda3b073342d2` de otro lado),
sin `VolumeSnapshots` CSI en todo el cluster. El label de grupo existe
(`recurring-job-group.longhorn.io/qbittorrent: enabled` en el PVC), pero el
grupo nunca disparó nada útil para este volumen.

## Timeline (lo que se probó)

- 2026-11-12 20:39Z: el volumen cae a `faulted` (`ReplicaSchedulingFailure`).
  `qbittorrent` queda en `Init` desde entonces — Navidrome todavía no existía
  en vivo, así que no lo rompió.
- 2026-11-13 ~19:55–19:58Z (lane `fix/qbittorrent-data-recovery`, con
  autorización S1 "cero torrents, vía libre"): escalé a 0 los cuatro
  deployments consumidores, borré PVC `media/qbittorrent-data`, PV
  `pvc-bf273f81…` (estaba `Released`, reclaim `Retain`) y el volumen
  Longhorn `pvc-bf273f81…`. Flux reconcilió `layer-05-apps` y recreó el PVC
  `Bound` al volumen nuevo `pvc-81e01195-5265-499f-a9ec-ca7ef9e5a00f`.
- El volumen nuevo nació **idéntico**: `detached faulted insufficient
  storage`, 0 réplicas a los 26s. El recreate vacío no destrabó nada — y esa
  es la evidencia que convierte el incidente de "volumen corrupto" en
  "disco sin headroom". Asentado en `odd/tasks/qbittorrent-data-recovery.md`
  L3–L4, commits `051932c3` + `3662454d` + `b1f5a433`.

## La aritmética que sí cierra

Disco único `athanor-node-01 /var/lib/longhorn/` (Longhorn):

- `storageMaximum 869723308032` (~870GB), `storageAvailable 336907468800`
  (~337GB), `storageScheduled 574451875840` (~574GB).
- Settings: `storage-reserved-percentage-for-default-disk 30` →
  `storageReserved 260916992409` (~261GB);
  `storage-over-provisioning-percentage 100` → sin overprovision.
- Capacidad scheduable real: `870 − 261 = ~609GB`.
  Headroom: `609 − 574 = ~35GB`. Una réplica nueva de 60Gi pide ~64GB.
  **35 < 64: no entra.** Por eso falla aunque `available` muestre 337GB y
  kubelet reporte `DiskPressure False` — miran cosas distintas.

De dónde sale lo scheduledo: 27 volúmenes `detached` suman ~429Gi, más una
pila de PVs `Released Retain` nunca podados. Ejemplos reales (solo nombro,
no toqué fuera de mi lane): `forgejo-db` 60Gi x3 (`pvc-057724b8`,
`pvc-b2b43d07`, `pvc-c32f1ccf`), `openbao` 15Gi/1Gi varios, y en mi lane
autorizado los tres huérfanos del ns viejo `qbittorrent` (migración de hace
3d, ya reemplazados en `media`): `pvc-be004cc8` 60Gi
(`qbittorrent/qbittorrent-data`), `pvc-b6600605` 5Gi (`qbittorrent/qbittorrent`),
`pvc-5f5fb4df` 1Gi (`qbittorrent/qui`). Esos tres liberan ~66Gi →
headroom `~35 + 66 = ~101GB > 64GB`, alcanza. Su borrado quedó en pausa
explícita a pedido del lane soulseek (single-writer): mi poda necesita su
aviso, no la ejecuto en silencio.

Dos trampas secundarias que el caso deja en evidencia:

1. **Grupo presente ≠ grupo protegiendo.** El PVC trae el label de grupo
   porque `pvc-data.yaml:23` lo declara, pero el caveat `:18-22` ya avisa:
   el label agregado DESPUÉS de provisionar no se copia al Volumen. Sin
   disparo observado no hay protección (`longhorn-recurring-jobs.md` exige
   verificar el firing; acá nunca hubo snapshots de este volumen).
2. **El nombre del volumen no es estable.** `volumeName` cambió de
   `pvc-bf273f81…` a `pvc-81e01195…` en el reprovision — la regla
   "re-resolve, never hardcode" (`longhorn-recurring-jobs.md`) no es
   estilo, es supervivencia.

## Qué hacer la próxima vez

1. Un `0/1 ContainerCreating` o `Init:0/1` masivo sobre el mismo claim con
   `volume is not ready for workloads` no es la app: es Longhorn. Ir al
   volumen (`state/robustness/conditions/replicas`) antes que al Deployment.
2. Ante `insufficient storage` con `available` alto, hacer la resta del
   headroom `(max − reserved) − scheduled` contra el tamaño pedido. El
   `available` de Longhorn y el `DiskPressure` del kubelet no deciden el
   scheduling de réplicas.
3. Un volumen `faulted` con 0 réplicas y sin backups no se "revive": se
   recrea (si está vacío/autorizado) o se restaura. Intentar el recreate
   igual sirve como experimento diagnóstico: si el nuevo nace igual, la
   causa es el disco, no el volumen.
4. Los PVs `Released Retain` son deuda de scheduling: cada uno retiene
   réplicas en el disco único. La higiene post-migración
   (`storage-pvc-lifecycle.md` sketch: suspender → identificar PV Retain →
   cuarentenar strays → recrear → verificar → borrar strays al final) va en
   el mismo PR que migra, nunca "después".
5. En cluster single-writer post-merge, un lane live a la vez: si otro lane
   toma el plano (acá soulseek tomó storage), se frena lo propio en
   `media/` + `longhorn-system/` y se sigue en docs/harness sin tocar vivo.
6. Navidrome sigue bloqueado por diseño hasta `Bound+attached+healthy` +
   `media/music 568:568` con FLAC reales (S1: librería vacía = valor cero;
   S5: nada de álbumes fake). El seed real espera fuente del humano.

## Follow-ups (dueños, no promesas)

- Poda de los 3 huérfanos del ns viejo (pausada, espera aviso soulseek).
- Guard `scripts/check-longhorn-health.sh` (faulted / 0 réplicas / grupo
  sin disparos, con baseline si se cablea a CI; si no, SIGNAL report-only).
- Fuente de FLAC reales para `media/music` (humano) y verify T4 por efecto.

## Cierre 2026-11-13 (lane soulseek, citar `odd/tasks/media-volume-recovery.md` + PR #460)

Dos correcciones a mi primera versión, ambas medidas por el otro lane: (1) la
reserva congelada era 243 GiB con piso 25% (ventana 70 GiB vs piso 202 GiB:
cero volúmenes de cualquier tamaño); el fix bajó reserva a ~40.5 GiB y piso a
10, con rollback registrado; (2) la poda de huérfanos nunca fue la causa (todo
Longhorn: 29 GiB sparse) — descartada por medición, no por headroom posterior.
Árbol final verificado por ambos lanes: raíz 0:568 intacta, `media` y `music`
en 568:568 con permisos 775 (el init recursivo limpió el setgid inicial, sin
efecto porque los escritores son 568:568). Detalle de propiedad y permisos en
el doc del lane soulseek; no se repite el diagnóstico acá.
