# ODD Fix: OpenBao transit 403 — origen único en fix/openbao

Header: rama `fix/openbao` (worktree dado, sin upstream = privada). Un solo origen para el token de autounseal: el Secret `openbao-transit-token` manda, el literal sale de git. Cirugía live puntual autorizada por el humano (ceremonia root del transit, sin imprimir ni persistir valores).

## Specs

- S1: `openbao esta roto` + log `Error configuring seal "transit": Error making API request. URL: PUT http://openbao-transit-svc.openbao.svc.cluster.local:8200/v1/transit/encrypt/autounseal-key Code: 403. Errors: * permission denied`.
- S2: `fixea`.
- S3 (autorización 2026-11-08): `Sí, autorizo cirugía live puntual` — re-crear key/policy/token del transit con ceremonia root explícita, sin exponer valores.
- S4 (alcance 2026-11-08): `Origen único ahora` — el Secret pasa a ser la única fuente y el literal sale de git, en esta rama.

## Tasks

- [x] T0 Verificar punto de partida (S1): main CrashLoop 403, transit Running unsealed, PVCs Bound — ruta: inline (fallback: explorer por cuota) — commit: ninguno (read-only). Hecho 2026-11-08.
- [x] T1 Origen único: main lee el Secret, literal fuera de git (S1,S4) — ruta: inline — commit: pendiente (slice con T3). Hecho: `BAO_TOKEN←openbao-transit-token/token` vía `extraSecretEnvironmentVars` (mecanismo chart-probado, ya usado para `BAO_UNSEAL_KEY`); `token` fuera del stanza (fuente primaria openbao.org/docs/configuration/seal/transit: token puede ser `BAO_TOKEN` env, literal en fichero desaconsejado; chart openbao-helm expone `extraSecretEnvironmentVars`).
- [x] T2 Migración secuenciada: DECISIÓN — tofu queda como escritor único (diseño, no flag-day) — commit: ninguno. Racional: el Secret tofu-ya-existente es el origen único real (transit lo lee desde el init y persiste en PVC 32d); no hay segundo origen mientras no se introduzca copia SOPS; tofu-provisiona/GitOps-consume respeta lanes y evita manipulación de valores + `state rm`. La baja del fichero tofu queda como migración futura opcional (runbook, Nota de diseño).
- [x] T3 Bootstrap ruidoso: fuera los `|| true` en key/policy/token (S1) — ruta: inline — commit: pendiente (slice con T1). Hecho: fallos ahora hacen CrashLoop con causa en vez de 403 aguas abajo.
- [x] T4 Runbook de rotación con ceremonia del usuario (S4) — ruta: inline — commit: pendiente (slice docs con T1/T3). Hecho: `docs/guides/openbao-transit-token-rotation.md` (solape obligatorio, rollback, log).
- [ ] T5 Cirugía live alineada al origen único + prueba (S3): key presente, round-trip encrypt/decrypt, main 1/1 — ruta: inline live (solo kubectl, valores jamás en chat/commits/memoria) — commit: ninguno (live state; si el script era el bug, el fix ya viaja en T1/T3).
- [ ] T6 Cierre: `rg` cero hits del literal fuera de historia, `check-base-integrity.sh --base forgejo/main --all`, ESO store Ready — ruta: inline — commit: ninguno.

## Scope

- IN: `infrastructure/controllers/core/security/openbao/base/helm-release.yaml` (stanza seal), `transit-deployment.yaml` (bootstrap), `tofu/openbao/base/transit_autonseal.tf` (baja), runbook docs, ADR solo si cabe sin inflar el slice (si no, follow-up).
- OUT: backup CronJob pin (`:latest` → pin), PSS runner, rediseño values más allá del seal, ESO como entrega del token (circular), parked tracks, valores de secretos en cualquier registro.

## Constraints

- Secretos: jamás imprimir/leer valores. Prohibido: SOPS cifrado, `.sops.yaml`, `.teller.yaml`, `Secret .data`, `gh/gt auth token`. Solo nombres/refs.
- Root token: solo la operación puntual autorizada (S3), por sustitución en un comando, sin `~/.vault-token`, sin eco.
- Remotos: `forgejo` canónico; `gt` PR contra `forgejo`. Rama privada (sin upstream): rebase permitido, merge/force-push solo con evidencia `git rev-parse @{u}` y cita de regla.
- Base integrity machine-verified antes de push; `main` local es espejo read-only de `forgejo/main`.

## TDD

Desactivado (fuente: tracks previos fix/refine + naturaleza IaC; no hay runner unitario). Verificación = inspección de manifiestos + prueba live por efecto (encrypt round-trip, main 1/1 estable, ESO Ready).

## Checks

- `rg -n "transit-root-token"` cero hits fuera de historia.
- Ambos lados leen el mismo origen (dos punteros file:line, un Secret).
- Bootstrap sin fallos silenciosos (ruta inspeccionada).
- `scripts/check-base-integrity.sh --base forgejo/main --all` PASS.
- Live: main 1/1, transit round-trip OK, `openbao-store` Ready.

## Log

- L1 (verbatim original): `openbao esta roto … kl -n openbao openbao-openbao-0 openbao … Error configuring seal "transit" … Code: 403 … permission denied … fixea`.
- L2 (2026-11-08): scopequiz → cirugía live SÍ + origen único en fix/openbao. Explorer delegado falló por cuota → fallback inline registrado.
- Evidencia viva: main 0/1 CrashLoop 23 restarts; transit 1/1 Running, unsealed, transit/ montado; PVCs Bound (15Gi + 1Gi); backup job Init:ImagePullBackOff (`openbao:latest`); ESO NotReady downstream.
- Causa (repo, sin valores): `helm-release.yaml:189` literal `transit-root-token` vs `transit-deployment.yaml:46-50,92` token ID desde Secret tofu-random (`transit_autonseal.tf:3-14`) + bootstrap con `|| true` (líneas 85-86,92).
- L3 (2026-11-08): T1/T3 implementados sin valores (11 ins, 4 del en 2 ficheros). T2 redefinido: tofu-escritor-único en vez de SOPS (cambio aceptado: S4 pedía UN origen, no SOPS en sí; evita ceremonia con valores y `state rm`). T5 pasa a verificación (el token del transit ya == valor del Secret desde el init; si el reconcile deja al main 1/1, no hace falta ceremonia root — la autorización S3 queda sin usar, buena noticia).
