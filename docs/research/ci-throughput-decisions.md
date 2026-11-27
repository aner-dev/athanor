# Decisiones de throughput de CI (2026-11-19)

Estado: decisión de arquitectura cerrada para esta ronda; implementación sujeta a lanes hijas y a las autorizaciones indicadas.

## Veredicto corto

Prioridad, de mayor a menor ROI medible:

1. **Volumen de triggers** (docs-only skip / path gate) — ataca 16 jobs × cada PR con worktrees docs-only.
2. **Capacidad y concurrencia** — medir 48 h, subir a 3 solo con evidencia; el cancel de runs suplantados **ya existe** por defecto en Forgejo.
3. **Caché** — condicional: solo si la baseline muestra trabajo cacheable real. Hoy la medición dice ~0.5 s/job. No se despliega servidor nuevo ni bucket sobre una suposición.
4. **Provider externo / R2** — bloqueado por autorización de destino y credencial; no es el cuello y duplica la superficie de secretos.

## 1. Triggers

Forgejo 17.0.1 (`mise run gt:agent -- api version` → `17.0.1+gitea-1.22.0`). Upstream Forgejo añadió `skip ci` por mensaje de commit con los strings por defecto de GitHub (commit `816e46ee7`, PR #28075), pero **no está verificado en esta instancia**. La convención del repo lo mantiene como PROPOSED/NOT VERIFIED. Acción: push controlado docs-only y observación de cero runs nuevos en 3 min; si no funciona, diseñar un job precompute con `needs.*.outputs` (un job-level `if:` no lee `steps.*.outputs`) y medir que el job adicional no consuma el ahorro.

## 2. Concurrencia

La reference de Forgejo Actions indica que **sin bloque `concurrency`**, Forgejo cancela automáticamente otras invocaciones del mismo workflow disparadas por `push` y `pull_request (synchronize)`. `pr-gate.yaml` no declara `concurrency:`, así que el comportamiento deseado ya está activo: no agregar un bloque nuevo sin antes medir una diferencia. El commit local `40dda330c` queda como historia, no como evidencia de configuración actual.

## 3. Caché: opciones evaluadas

La config del runner (v11 `internal/pkg/config`, `Cache` struct) expone `enabled`, `dir`, `host`, `port`, `proxy_port`, `external_server`, `actions_cache_url_override` y `secret`. Hoy: `enabled: true`, `dir: /tmp/actcache`, `host: ""`; el directorio vive dentro del pod y es efímero. `XDG_CACHE_HOME=/tmp/mise-cache` también es efímero por contenedor.

| Opción | Qué requiere | Ahorro esperado | Veredicto |
| --- | --- | --- | --- |
| A. Persistir `dir` del servidor interno | PVC/hostPath montado en el runner pod + mount del sidecar/daemon | Solo se materializa si hay un step `actions/cache` que lea/escriba | **Primer candidato** si T1 muestra trabajo cacheable; barato y reversible |
| B. Vendorizar `data.forgejo.org/actions/cache` (o `actions/cache`) | Auditoría de acción nueva, conforme a la doctrina de vendoring (solo `checkout` está vendoreado) | Hoy ~0.5 s/job según TIL 2026-11-01 | **No-build** con la evidencia actual; reabrir solo si cambia el toolchain |
| C. `gha-cache-server` (Rust, drop-in) en clúster | Deployment, CNP, storage filesystem o S3, imagen pinneada, digest, health | Útil para builds Rust/Go reales; no para `mise install` | **Condicional**: lane separada si aparece un job con artefactos caros |
| D. Mismo server con S3 en RustFS | Nuevo bucket (ADR-047), contrato FORMA, ExternalSecret, CNP a RustFS | Igual que C, más durabilidad | **Condicional**: solo después de C y con contract/`bao:converge`/`bao:audit` |
| E. Backend cloud con free tier (R2: 10 GB-month, egress gratis) | Destino + credencial autorizados por el operador, egress y DNS externos | Igual que D, con dependencia externa | **Bloqueado**: la disponibilidad del free tier no es autorización; no se hace recon remoto |

Conclusión: no se crea bucket, servidor ni credencial en esta ronda. La palanca barata es A + B **si y solo si** la baseline justifica el ahorro.

## 4. Capacidad

`capacity: 2` después de `d22f5ac6f` (load 24/12 con 3 y 222 kustomizations ×2-3 renders). El host medido hoy tiene 6.7 GiB disponibles y `si/so=0`; el render pesado ya fue reducido a la mitad. Acción: observar 48 h de `forgejo_ci_job_cpu_cores`, `forgejo_ci_sampler_jobs` y load; probar 3 con rollback inmediato si p95 de load >12/12, swap activo o sube el wall time. Sin esto, subir capacity es repetir el error de noviembre.

## 5. Cómo se considerará exitosa la ronda

- Reducción medible del wall time mediano por PR y de los CPU-segundos agregados por gate, con antes/después de la misma fuente (`ci-watch` por job y sampler/cost watcher).
- Cero GATEs nuevos en rojo y cero secretos nuevos sin contrato.
- Cada slice con su PR, review en sesión fresca, CI verde y post-merge testing completo (incluida la mitad cluster de `testing:contract`).

## Fuentes

- Forgejo Actions reference: <https://forgejo.org/docs/latest/user/actions/reference/>
- Forgejo runner configuration: <https://forgejo.org/docs/latest/admin/actions/configuration/>
- Forgejo runner `Cache` struct: <https://pkg.go.dev/code.forgejo.org/forgejo/runner/v11/internal/pkg/config>
- `skip ci` upstream: commit `816e46ee7` (Forgejo PR #28075)
- gha-cache-server: <https://gha-cache-server.falcondev.io/storage-drivers>
- Cloudflare R2 pricing: <https://developers.cloudflare.com/r2/pricing/>
- Internas: `odd/tasks/ci-throughput-plan.md`, `odd/tasks/ci-job-metrics.md`, `docs/til/2026-11-01-ci-setup-resolving-not-downloading.md`, `docs/research/ci-provider-reanalysis.md`
