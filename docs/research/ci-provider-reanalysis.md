# Reanálisis: providers externos para correr el CI (2026-11-19)

Estado: decisión revisada, sin cambio de arquitectura. Forgejo Actions sigue siendo el gate autoritativo.

## Contexto

La sesión anterior (`odd/tasks/ci-queue-cache.md`, S3/S4/S6 y L2) descartó el split/switch a GitHub Actions como camino autoritativo: requería una migración grande. El operador pidió reanalizarlo con los datos de observabilidad ya disponibles.

## Datos nuevos y viejo dato corregido

- Costo: GitHub Actions hosted Linux 2-core cuesta USD 0.006/minuto (1-core USD 0.002), con redondeo **por job**. El run 1209 del gate tuvo ~7 minutos de trabajo real distribuidos en 16 jobs; facturación estimada ≈ 16 min ≈ **USD 0.10 por PR**. El costo no es el bloqueo. Fuente: <https://docs.github.com/en/billing/reference/actions-runner-pricing>.
- El caché no era la palanca: `docs/til/2026-11-01-ci-setup-resolving-not-downloading.md` mide `mise install` en 2.4–4.5 s/job, de los cuales ~2–4 s son resolución de versiones (`yayamlls`) y solo ~0.5 s es cacheable. La meta histórica de 40–60 s con `actions/cache` quedó refutada por medición.
- El host no está en presión: 27 GiB totales, 6.7 GiB disponibles, swap usado pero sin `si/so` activo, load ~8 sobre 12 cores, 0 contenedores de job al medir. La CPU baja del 99% al 28–40% es una mejora real, pero no convierte al host en un cuello que justifique pagar capacidad externa.
- Los gates siguen siendo el costo: 6 jobs con `Detect→Setup` ya optimizados; los otros 6 necesitan la toolchain para su trabajo, no para un gate skippeable (`odd/tasks/ci-observability-hardening.md` T4).

## Por qué no migrar ahora

1. **Checkout vendoreado**: `.forgejo/actions/checkout@main` es un path interno del repo. En GitHub no resuelve; reemplazarlo es vendoring + auditoría de una acción nueva, no un cambio de `runs-on`.
2. **Secretos**: SOPS + Teller + OpenBao/ESO con home único. Llevar secretos a GitHub duplica el dominio de fuga y exige un ceremony nuevo.
3. **Imágenes y registros**: las imágenes de runner viven en el registry de Forgejo con digest pinneado en `apps/forgejo-runner/base/helm-release.yaml`.
4. **Gate plumbing**: auto-merge, `gt`, base integrity contra `forgejo/main`, branch protection y firmas están atados a Forgejo.
5. **Política de remotos**: AGENTS.md declara GitHub como mirror-only; ejecutar trabajo remoto o transferir archivos requiere autorización explícita de destino, operación y credencial. La disponibilidad técnica no es permiso.
6. **No elimina trabajo**: un runner hosted quita contención del host, no acorta los gates. Hoy la contención no es el cuello medido.

## Cuándo revisar

Solo con evidencia nueva: (a) espera en cola media sostenida medida vía timings de API (actualmente bloqueados por auth humana en `odd/tasks/ci-job-metrics.md` T2), y (b) imposibilidad demostrada de absorberla con trigger volume y capacity local. En ese caso, una lane **shadow no autoritativa** podría evaluarse con autorización remota y credenciales separadas. No como reemplazo del gate.

## Fuentes internas

- `odd/tasks/ci-queue-cache.md`
- `odd/tasks/ci-perf-cache.md`
- `odd/tasks/ci-job-metrics.md`
- `docs/til/2026-11-01-ci-setup-resolving-not-downloading.md`
- `docs/til/2026-11-09-ci-cache-ephemeral-cpu-spikes.md`
