# ODD: fix-ci-image-assembly — pipeline-built image CrashLoops (dynamic binary)

**Objective:** merge-push builds a RUNNABLE image; layer-05 green on the S4.5 bar (scan Ready + automation Ready + tags + pin + deploy healthy).

**Branch:** `fix/ci-image-assembly` (worktree `~/workspaces/homelab.fix-ci-image-assembly`, base `forgejo/main@422cfecd`). Parent lane `fix/image-automation-trio` (#228 merged; trio Ready, pin `422cfecd` live).

**Route:** diagnose-first (done) → fix directo-inline → PR (merge humano) → trial merge-push autodemostrable → verificación live. **TDD:** off; verificación por efecto. **Delivery:** ask-on-risk.

## Specs

- **S1 (root cause, probado).** Run 424 pusheó sin ensamblar visible (solo login+push en 10s; el import no corre en ese log porque el step... no — el step SÍ corre import; el log solo muestra 3 push. Da igual: la imagen resultante `/static-web-server: no such file`). Binario aqua s-s 2.44.1 = ELF dinámico (interpreter `/lib64/ld-linux-x86-64.so.2`, NEEDED libgcc_s/libm) en rootfs VACÍO → ENOENT en exec. T1 GREEN solo probó import+tag, nunca exec. Primera ejecución real = hoy (pod `d758fcd69` CrashLoop; pod viejo `7876975c7f` con imagen human-built sigue sirviendo — sin outage).
- **S2 (diseño elegido: pull/create/commit).** Pull de la imagen upstream PINNEADA (== digest stage-2 del Containerfile, single source of truth, sin segundo flavor binario) + `create` (valida, no ejecuta — patrón probado) + `cp` del site + `commit` con USER/ENV. Descartadas: (a) musl vía toolchain (mise `github:`/`aqua:` resuelven gnu; pelear asset-override introduce drift de paridad); (b) loader+libs a mano en IMGROOT (acoplado a versión, frágil); (c) pull+tag pelado (upstream corre root:80; el deployment exige USER 65532 + SERVER_PORT=8080 baked).
- **S3 (nudos técnicos).** `ignore_chown_errors=true` en `[storage.options]` (capas upstream 1000-owned, run-394; archivos caen root-owned, modos 755 intactos → ejecutable por 65532). `cp` a contenedor created (no running) + `commit` son storage ops, mismo nivel de privilegio que import (fail-closed: si falla, no hay push). `create` ya validado con helpers (run-388/389/392). Trivy: `/tmp/imgroot` desaparece → `podman save` + `trivy image --input` (docker-archive, sin daemon).
- **S4 (trial autodemostrable).** El fix toca el comentario CI PARITY del Containerfile (`src/portfolio-site/**` dispara merge-push) → el merge del PR genera el run que lo prueba. Verde = imagen corre; rojo = fail-closed, pin intacto.
- **S5 (barra de cierre).** Nuevo `:latest` pushed → policy elige → pin-commit → rollout sano (pod Running, gateway 200) + layer-05 green. L2-render base-red out-of-scope.

## Tasks

- [ ] T0 — Prueba local del mecanismo (pull/create/cp/commit/run/curl) — evidencia antes del PR.
- [ ] T1 — Workflow: reescribir assembly en build-verify + merge-push; trivy a save+input; comentario PARITY; doc estándar.
- [ ] T2 — PR + trial merge-push + verificación S5.

## Log

- L1 — Hallazgo 2026-10-30: tras #228, trio Ready + pin `422cfecd`, pero el rollout cuelga (pod nuevo CrashLoop `exec /static-web-server: no such file or directory`). Causa: binario dinámico + rootfs vacío (file(1) del store mise). Pod viejo con imagen human-built sigue en servicio.
- L2 — Trial 439 RED (fail-closed, pin intacto): `[storage.options]` dentro de containers.conf es IGNORADO (storage lee storage.conf) → pull muere en lchown como run-394. Fix: storage.conf dedicado vía CONTAINERS_STORAGE_CONF + touch PARITY que dispara el re-trial (rama fix/ci-image-storage-conf).
