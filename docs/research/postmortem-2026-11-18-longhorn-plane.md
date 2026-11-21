# Postmortem — Longhorn: 42 volúmenes sin cobertura y apagados sin orden (2026-10-28 → 2026-11-18)

**Estado:** cerrado en diseño e implementación; verificación final pendiente del primer firing 03:10 post-merge.
**Severidad:** todo el plano de datos en riesgo silencioso — 42/46 volúmenes con cero snapshots y cero backups, incluyendo DBs irreplaceable (forgejo, authelia, openbao); más 19 apagados inseguros / 448 ciclos sin procedimiento.
**Trackers canónicos:** `odd/tasks/longhorn-plane-review.md` (L1–L15), `odd/tasks/longhorn-chaos-testing.md` (P1–P4), ADR-131.

## 1. Resumen para el que tiene 60 segundos

El repo declaraba 38 RecurringJobs por app y el cluster mostraba jobs agendados en verde, pero ningún grupo matcheaba ningún volumen: los 42 volúmenes llevaban solo el label `default` y ningún job targeteaba `default`. Cobertura declarada como texto, no como efecto. En paralelo, el apagado diario con `doas poweroff` en OpenRC no ordenaba nada (sin unit, sin drain, sin detach) sobre un historial de volúmenes corruptos. El fix fue en 5 capas: reboot procedure + `safe-poweroff.sh`, observabilidad por volumen (watcher + alerts + dashboard), ADR-131 por clases de vida, 4 class jobs, 18 labels live — y un loop de rotura con probes descartables que probó job→snapshot→restore→reattach en vivo, con FINAL ZERO de restos.

## 2. Impacto

| Plano | Estado durante el incidente |
|---|---|
| 42 volúmenes (`default`-only) | **Sin protección**: 0 snapshots, 0 backups; incluía forgejo-data/db/wal, authelia, openbao, grafana, victorialogs/traces |
| 4–6 volúmenes con grupo app | Únicos con snapshots (komga, headscale, qbittorrent-data, chaptarr + romm tarde) |
| Backups S3 de todo el fleet | **1 objeto** (headscale, 19 días) |
| Apagado diario | 19 unsafe / 448 ciclos; corrupción histórica de volúmenes + CSI |
| Clúster en general | Sano y corriendo; el riesgo era durmiente, no outage |

## 3. Línea de tiempo

| Cuándo | Qué | Evidencia |
|---|---|---|
| 2026-10-28 | Medido: cero jobs en `default`, stamp `default` inerte en todos los volúmenes; jobs por app sin miembros | `docs/conventions/longhorn-recurring-jobs.md` + L4 |
| 2026-10-29 | Substrato S3 roto (`longhorn-s3-secret` inexistente) → fix por lanes; BackupTarget vuelve `available:true` | `odd/tasks/longhorn-s3-substrate.md` L2–L7 |
| 2026-11-12/13 | Volumen `pvc-bf273f81` faulted (réplica perdida sin backup); probe 1 GiB demuestra que el label PVC no propaga | membership task L2, `docs/guides/hardware-inventory.md:66` |
| 2026-11-18 am | Censo live: 46 vols (42 solo `default`), 38 jobs / 19 grupos / cero en `default`, snapshots=4, backups=1 | parent `kubectl`, L5 |
| 2026-11-18 | ADR-131 Proposed (clases de vida) + convención class-first + 4 class jobs + 18 labels live + read-back | PR #616, L6–L10/L13–L14 |
| 2026-11-18 | Loop de rotura P1–P4 verde: 2 firings True, restore sha-idéntico, corrupción detectada y reparada, reattach, control negativo congelado, FINAL ZERO | `odd/tasks/longhorn-chaos-testing.md`, PR #2 (este lane) |
| 2026-11-18 | PR #616: CI 16/16, fresh-review GO, merge `bde1d3f85`; jobs reconciliados live <2 min | L11 + merge notes |
| pendiente | Primer firing 03:10 post-merge; retiro de 19 pares legacy; aceptación ADR-131 | TIL firing-not-label |

## 4. Mediciones (comando + salida, resumida)

- `kubectl -n longhorn-system get volumes.longhorn.io -o jsonpath` → 42/46 con solo `recurring-job-group.longhorn.io/default`.
- `kubectl -n longhorn-system get recurringjobs` → 38 jobs, 19 grupos, cero en `default`.
- `snapshots/backups` → 4 / 1 en todo el fleet.
- Job de prueba `chaos-test-snap` (cron `*/2`, grupo `chaos-test`) → 2 executions, 2 snapshots `readyToUse: True` en ≤5 min; borrado el job → conteo congelado (causalidad ambas direcciones).
- Restore: VolumeSnapshot ready 30s → PVC nuevo → sha idéntico `74ea9d…`; corrupción `7a4339…` detectada por mismatch y reparada desde snapshot pre-corrupción.
- Teardown Retain: sin GC automático (PV `Released` + volume CR + snapshots cuelgan); `kubectl delete` se cuelga en finalizers → `--wait=false` + orden PVC→PV→snaps→vols → cero en 6 clases.

## 5. Hipótesis descartadas

1. **"El label en el PVC alcanza"** — refutada 2026-11-13 por probe: annotation y label dan el mismo volumen solo-`default`.
2. **"Un job en grupo `default` lo arregla todo"** — rechazada: impone una retención a decenas de volúmenes y choca con ADR-114 (colas re-descargables ≠ biblioteca); la convención lo prohíbe desde 2026-10-28.
3. **"Etiquetar per-app los 42"** — rechazada: 42 mutaciones a ciegas + duplicación del gasto S3; la forma correcta son 3 clases.
4. **"systemd solo lo ordena"** — refutada: systemd ordena lo que declara una unit; sin unit el corte es igual de abrupto. Por eso doble vía (guard OpenRC ya + unit en la migración).
5. **"Probarlo en k3d"** — descartado: Longhorn necesita bloque/iSCSI real; el loop fue live-descartable con cero restos (precedente 2026-11-13).

## 6. Fix (5 capas, PR #616 + este lane)

1. `scripts/safe-poweroff.sh` + reboot procedure (plan-mode default, `--poweroff` única vía destructiva).
2. Watcher extendido (ATTACHED/SNAP-AGE/BACKUP-AGE/GROUP-DRIFT, STALE 7d/21d) + suite 31 green + blindspot alerts + dashboard inline solo con series verificadas.
3. ADR-131 + convención class-first.
4. 4 class jobs (`irreplaceable` snap+backup, `irreplaceable-local` snap, `renewable` snap).
5. 18 labels live con read-back (6+3+9); skill `longhorn-lifecycle-audit` para clasificar lo que venga.

## 7. Lecciones (una idea por doc, linkeado no copiado)

- [TIL firing-not-label](../til/2026-11-18-longhorn-firing-not-label.md): la label no protege, el firing sí; job antes que label.
- [TIL retain-no-autogc](../til/2026-11-18-longhorn-retain-no-autogc.md): Retain no hace GC; teardown manual en orden + `--wait=false`.
- [TIL mount-propagation](../til/2026-02-26-longhorn-mount-propagation-rshared.md): el hook `mount --make-rshared` es del host y no persiste (precedente de por qué el shutdown vive fuera de git).
- Skill `longhorn-lifecycle-audit`: headplane/runner → `renewable` confirmado, `detached ≠ orphan` (manda `Bound`).

## 8. Lo que queda (no escondido)

- Firing 03:10 post-merge (veredicto real de cobertura) + aceptación ADR-131.
- Retiro de los 19 pares legacy (duplican gasto S3 en `renewable`) + 22 orphans `Released` (345 GiB, DO-NOT-LABEL hasta dueño).
- Reboot físico con `safe-poweroff.sh` en ventana diurna (veredicto al cierre del lane).

## 9. Post-merge reboot proof (2026-11-20)

El último ítem pendiente de §8 (reboot físico) se cerró con un loop live post-merge. Salieron dos bugs del script, ambos por asumir comportamiento multi-nodo en un clúster de un solo nodo:

| Bug | Síntoma medido | Fix |
|---|---|---|
| Evicción con `--drain` | PDBs `blocky` (`maxUnavailable: 1`) e `instance-manager` (`minAvailable: 1`) nunca se pueden satisfacer sin otro nodo: 3 min de loop → `STOPPED (host still up)` | En single-node se omite la evicción; `--drain` solo aplica donde existe un destino |
| Wait de detach pre-stop | Los 29 volúmenes siguen `attached` hasta que para k3s; el wait consumió 180 s → `STOPPED (host still up)` | En single-node se omite el wait; el detach se verifica post-boot, no antes |

Tres intentos en el mismo host: (1) loop de PDB, 3 min, host arriba; (2) detach-wait, 180 s, host arriba; (3) con ambos fixes: pasos 1-3 limpios, `doas rc-service k3s stop` tardó 3m6s, `doas reboot`, nodo `Ready`, 29 volúmenes `attached healthy`. Post-boot: **0 corrupciones reales**, 1 `faulted` = orphan preexistente `pvc-2ac3eeb9…` (`Released`, geocode/nominatim); 18 labels de clase + 4 class jobs + 7 snapshots intactos. El baseline en `/tmp` se perdió con el reboot: el rule de `$HOME` está en el [TIL](../til/2026-11-20-longhorn-single-node-no-drain.md); el procedimiento operador, en la [guía](../guides/safe-poweroff-human-guide.md) §Failure playbook.

**Veredicto:** el shutdown ordenado funciona en este host. La hipótesis de corrupción por apagado sin orden sigue siendo el riesgo que motivó el fix, pero los dos intentos bloqueados fueron bugs del script, no daño de Longhorn; el ciclo limpio no perdió datos de volúmenes. (el firing 03:10 sigue pendiente, §8). Regla normativa: [host-shutdown-standard](../conventions/host-shutdown-standard.md) — `safeoff`, nunca `doas poweroff` crudo.
