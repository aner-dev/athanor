# ODD Fix: OpenBao transit 403 — origen único en fix/openbao

Header: rama `fix/openbao` (worktree dado, sin upstream = privada). Un solo origen para el token de autounseal: el Secret `openbao-transit-token` manda, el literal sale de git. Cirugía live puntual autorizada por el humano (ceremonia root del transit, sin imprimir ni persistir valores).

## Specs

- S1: `openbao esta roto` + log `Error configuring seal "transit": Error making API request. URL: PUT http://openbao-transit-svc.openbao.svc.cluster.local:8200/v1/transit/encrypt/autounseal-key Code: 403. Errors: * permission denied`.
- S2: `fixea`.
- S3 (autorización 2026-11-08): `Sí, autorizo cirugía live puntual` — re-crear key/policy/token del transit con ceremonia root explícita, sin exponer valores.
- S4 (alcance 2026-11-08): `Origen único ahora` — el Secret pasa a ser la única fuente y el literal sale de git, en esta rama.

## Tasks

- [x] T0 Verificar punto de partida (S1): main CrashLoop 403, transit Running unsealed, PVCs Bound — ruta: inline (fallback: explorer por cuota) — commit: ninguno (read-only). Hecho 2026-11-08.
- [x] T1 Origen único: main lee el Secret, literal fuera de git (S1,S4) — ruta: inline — commit: d5efe547 (slice con T3). Hecho: `BAO_TOKEN←openbao-transit-token/token` vía `extraSecretEnvironmentVars` (mecanismo chart-probado, ya usado para `BAO_UNSEAL_KEY`); `token` fuera del stanza (fuente primaria openbao.org/docs/configuration/seal/transit: token puede ser `BAO_TOKEN` env, literal en fichero desaconsejado; chart openbao-helm expone `extraSecretEnvironmentVars`).
- [x] T2 Migración secuenciada: DECISIÓN — tofu queda como escritor único (diseño, no flag-day) — commit: ninguno. Racional: el Secret tofu-ya-existente es el origen único real (transit lo lee desde el init y persiste en PVC 32d); no hay segundo origen mientras no se introduzca copia SOPS; tofu-provisiona/GitOps-consume respeta lanes y evita manipulación de valores + `state rm`. La baja del fichero tofu queda como migración futura opcional (runbook, Nota de diseño).
- [x] T3 Bootstrap ruidoso: fuera los `|| true` en key/policy/token (S1) — ruta: inline — commit: d5efe547 (slice con T1). Hecho: fallos ahora hacen CrashLoop con causa en vez de 403 aguas abajo.
- [x] T4 Runbook de rotación con ceremonia del usuario (S4) — ruta: inline — commit: d5efe547 (slice docs con T1/T3). Hecho: `docs/guides/openbao-transit-token-rotation.md` (solape obligatorio, rollback, log).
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
- L4 (2026-11-08): commit d5efe547 (4 ficheros, +117/-4). Hook de slice avisa: 88 commits / 4593 líneas en fix/openbao desde main — la base puede estar vieja; antes del PR: `git fetch forgejo`, declarar private/shared con `git rev-parse @{u}`, rebase si privada, y `scripts/check-base-integrity.sh --base forgejo/main --all`. Push y PR son decisión tuya, no van en este turno.
- L5 (2026-11-08 post-merge #324): Flux aplicó v14 y BAO_TOKEN sí llega al STS (mecanismo probado), pero el 403 SIGUE: el VALOR del Secret no es un token válido en transit. Secret tocado 2026-10-11 vs bootstrap ~2026-10-06 → mismatch por rotación o expiración (reparación idéntica). Ceremonia humana con root del transit (S3): re-crear token con ID == valor actual del Secret, verificar, restart del STS. Si el root no está en KeePassXC, generarlo vía unseal key del volumen.
- L6 (2026-11-08 rebuild autorizado por fases): root del transit irrecuperable (entrada KeePassXC sin historial y 403 con valor limpio; generate-root -init también 403 sin auth; sin state local de tofu). Re-init del transit invalida la master key del main → se pierde todo su contenido. Estrategia: Fase 0 inventario harvest read-only (Gate 0b: cero unknowns, NADA se borra) → disposición por secreto con el humano → wipe+init transit (root nuevo a KeePassXC YA) → re-init main (recovery keys a KeePassXC) → reseed → verificación → higiene (rekey por unseal expuesta, backup pin). Cada paso destructivo se confirma aparte.
- L7 (2026-11-08 R0 inventario, scouts por cuota → inline con fallback): 28 ExternalSecrets (todos False) en 1 store (openbao-store Invalid). Registros únicos: k8s/atuin/atuin (uri+s3), k8s/ddns-updater/ddns-updater (api_token), k8s/headplane/headplane (cookie+api_key), k8s/linkding/linkding (admin+db CNPG+s3), k8s/renovate/renovate (token), k8s/forgejo/forgejo (db CNPG+admin+internal+secret_key+s3+metrics), k8s/forgejo-runner/forgejo-runner (uuid+token), k8s/grafana/grafana (admin), k8s/cert-manager/desec (api_token), k8s/cloudflare/api-token, k8s/cloudflared/tunnel-token, k8s/rustfs/rustfs (access+secret — RAÍZ S3, no rotar jamás), k8s/longhorn/longhorn (s3+endpoint), k8s/velero/velero (s3), k8s/victoriametrics/victoriametrics (snapshot+reload+blackbox), k8s/victoriametrics/rustfs (s3_config), k8s/personal-site/registry-pull y k8s/portfolio-site/registry-pull (registry user/pass). Clasificación propuesta: harvest-live = DBs (forgejo/linkding/atuin), S3-raíz, headplane, runner; re-issue-live = renovate/cloudflare/tunnel/desec/registry; fresh-safe = grafana admin, forgejo admin, metrics. Unknowns Gate 0b (resueltos 2026-11-08): store auth = k8s auth rol external-secrets (se recrea con tofu en R3); flux deploy key = Secret estático flux-system/flux-system (no lo toca el rebuild); finance-hub no existe en git (solo doc) → su ES vive solo en cluster, el humano lee su remoteRef (nombres) con kubectl; sensitive-config se asume mismo record k8s/forgejo/forgejo (verificar en R1). Restos: ninguno bloqueante.
- L8 (2026-11-08 R1 cerrada): cosechados forgejo db, rustfs s3, grafana admin, forgejo admin, ddns token, headplane (humano → KeePassXC). linkding/atuin/coder no desplegados → fresh en reseed. Re-emitibles post-verde: renovate, runner, cloudflare/desec/tunnel, registry-pull. R2 plan: R2.1 línea temporal root.token en bootstrap (repo→PR→Flux, verifica sin init) → R2.2 wipe PVC + init (destructivo, confirmado aparte; root+unseal nuevos a KeePassXC YA) → R2.3 quitar línea temporal → R2.4 rm root.token. Main no puede reusar master key vieja (key nueva) → R3 re-init + reseed.
- L14 (2026-11-08, recuperado de fix/openbao-transit-reinit — rama mergeada, línea sin commitear preservada acá): main re-desellado tras duplicate-ID (el bootstrap ya había creado el token bien); restart del STS → main 1/1 vía transit nuevo; cadena seal probada por efecto. Valor del Secret expuesto en chat por split de pegado → COMPROMETIDO, rotación agendada en R5 post-reseed.
- L15 (2026-11-09 cierre R5): rotación del db_password de forgejo ejecutada y verificada — ALTER ROLE directo (gosu sobra, uid 26), `bao kv put` de un campo TRUNCA el record (rescatado desde v3 → v5 completa), converge preserved=38, ESO True frescos, rollout ok 1/1, root 200, runner FetchTask 200. NP en KeePassXC (humano). Revoke id38 personal-site-registry-pull por CLI (204).
