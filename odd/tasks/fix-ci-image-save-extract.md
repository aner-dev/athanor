# ODD: fix-ci-image-save-extract — job NEVER unpacks foreign layers (oras-fetch assembly)

**Objective:** merge-push builds a RUNNABLE image; layer-05 green on the S4.5 bar (scan Ready + automation Ready + tags + pin + deploy healthy).

**Branch:** `fix/ci-image-save-extract` (worktree `~/workspaces/homelab.fix-ci-image-save-extract`, base `forgejo/main@1f016f3c`). Parent rounds: #228 (trio Ready, pin `422cfecd`), #229 (pull/create/commit — trial 439 RED), #230 (storage.conf — trial 442 RED).

**Route:** diagnose-first (done) → fix directo-inline → PR (merge humano) → trial merge-push autodemostrable → verificación live. **TDD:** off; verificación por efecto. **Delivery:** ask-on-risk.

## Specs

- **S1 (root cause, probado).** Run 424 pusheó sin ensamblar visible (solo login+push en 10s; el import no corre en ese log porque el step... no — el step SÍ corre import; el log solo muestra 3 push. Da igual: la imagen resultante `/static-web-server: no such file`). Binario aqua s-s 2.44.1 = ELF dinámico (interpreter `/lib64/ld-linux-x86-64.so.2`, NEEDED libgcc_s/libm) en rootfs VACÍO → ENOENT en exec. T1 GREEN solo probó import+tag, nunca exec. Primera ejecución real = hoy (pod `d758fcd69` CrashLoop; pod viejo `7876975c7f` con imagen human-built sigue sirviendo — sin outage).
- **S2 (diseño elegido: oras-fetch).** `oras manifest/blob fetch` copia blobs SIN unpackear (sin chown); tar + `chown -R 0:0` en el job fs (real root) + site overlay + `podman import` con `--change` (USER/ENTRYPOINT/ENV/EXPOSE). Descartadas: pull+unpack (vfs no puede lchown, ningún knob lo cubre — runs 439/442); save local (requiere pull previo); musl vía toolchain (mise resuelve gnu); loader+libs a mano (frágil).
- **S3 (nudos técnicos).** Solo los layer tarballs se extraen (el config JSON falla el gate `tar -t` y se saltea); fail-closed en cualquier error real. `oras` ya está pineado en el repo (1.3.4) — entra a las listas scoped sin lock nuevo. Trivy: `save` de la imagen importada + `--input` (sin cambios).
- **S4 (trial autodemostrable).** El fix toca el comentario CI PARITY del Containerfile (`src/portfolio-site/**` dispara merge-push) → el merge del PR genera el run que lo prueba. Verde = imagen corre; rojo = fail-closed, pin intacto.
- **S5 (barra de cierre).** Nuevo `:latest` pushed → policy elige → pin-commit → rollout sano (pod Running, gateway 200) + layer-05 green. L2-render base-red out-of-scope.

## Tasks

- [x] T0 — Prueba local por partes (oras fetch → blobs en disco; tar extract; binario static idéntico BuildID 55462c65; import+run de tarball root-owned → 200). El run/curl punta-a-punta del mecanismo viejo QUEDA como evidencia del patrón import; el trial CI es fail-closed.
- [x] T1 — Workflow reescrito (ambos jobs) + oras en listas scoped + PARITY + doc estándar.
- [ ] T2 — PR + trial merge-push + verificación S5.

## Log

- L1 — Hallazgo 2026-10-30: tras #228, trio Ready + pin `422cfecd`, pero el rollout cuelga (pod nuevo CrashLoop `exec /static-web-server: no such file or directory`). Causa: binario dinámico + rootfs vacío (file(1) del store mise). Pod viejo con imagen human-built sigue en servicio.
- L2 — Trials 439/442 RED fail-closed (pin intacto): pull unpack muere en lchown; `[storage.options]` en containers.conf se ignora y el storage.conf dedicado SÍ se lee pero vfs unpack igual falla → ningún knob cubre este path. PIVOT oras-fetch (esta rama).
