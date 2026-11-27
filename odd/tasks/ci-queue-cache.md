# ci-queue-cache — cola Forgejo: recorte jobs + caché S3 + capacity medida

Parent track: odd/tasks/ci-perf-cache.md (PR #263 mergeó capacity 2→3, luego revert a 2 por load 24/12).
Lane: perf/ci-queue-cache off forgejo/main @3600e746d. Validación: L2-L3 local (kustomize build + kubeconform + yamllint), sin k3d — la cola corre en host vía podman, k3d no prueba wall time y consume los mismos 12 hilos.

## Specs

- S1: "La verdad que desplegar y haber desplegado 4GO Actions fue algo increíble."
- S2: "Splitting between 4. CI Actions y GitHub Actions."
- S3: "O incluso un 100% switch towards GitHub Actions."
- S4: "designar, como dije antes, algunos work trees para que tiren si hay en github y otros en 4."
- S5: "Sería buena idea desplegar dos o incluso tres instances de forge."
- S6: "Podríamos a través de desplegar dos o tres runners más de Forcheyo tener un procesamiento si hay en paralelo y mejorar mucho la performance y no depender de GitHub Actions."
- S7: "prefiero hacer la implementacion mas optima, y que ejeucte todo, pero si eso va a disrupcionar worktrees ejecutando ahora mismo, seria mejor idea eivitarlo cierto?"
- S8: "si arma, pero ejecuta cuando estes listo, ejecutemos!"
- S9: "quiza spinear un k3d cluster para isolation es buena idea?"
- S10: "No Virable Devices Found Tengo ese problema en la laptop" → segundo host bloqueado hasta fix humano.

## Tasks

- [x] T1 (S8, route: inline, lane: L2-L3 local): lane + este doc como commit #1. Commit: 2cfba5ba.
- [x] T2-rev (S2/S4/S7, route: inline): fix mínimo path-gated — Setup de adr-lint después del detect, unificar a github.base_ref y fail-open, sin precompute job. Un `if:` de job no lee `steps.*.outputs`; el precompute sumaría 1 job + 5 checkouts y no llega a 7. Commit: bf812040.
- [ ] T3-rev (S6, route: inline): S3 `cache.s3.*` inválido en runner 13.2.0 — el struct Cache solo acepta enabled/dir/host/port/proxy_port/external_server/actions_cache_url_override/secret (config.go tag v13.2.0); `cache.s3.*` es de Gitea, no Forgejo. Sin bucket CI (ADR-047) y sin ExternalSecret/contract para runner S3. Se difiere a bake de imagen o upstream; este slice no toca runner. Commit: pendiente.
- [ ] T4 (S6/S7, route: inline, ventana idle): `capacity: 2 → 3` + 48h `forgejo_ci_job_cpu_cores` y swap. Solo con `ci:watch` verde. Commit: pendiente.
- [ ] T5 (S5 descartado, route: none): 2-3 instancias Forgejo rechazadas — el paralelismo lo dan runners, no instancias; duplica Postgres/PVC/backup en mismos 12 hilos.
- [ ] T6 (S3/S4 descartado, route: none): split/switch GitHub descartado como gate autoritativo — dos verdes, rewrite transporte, SOPS/secret boundary. Queda escape hatch de un worktree informativo.
- [ ] T7 (S10, route: blocked): segundo host físico (laptop 4GB) bloqueado hasta fix boot humano.

## Log

- L1 (request verbatim): "La verdad que desplegar y haber desplegado 4GO Actions fue algo increíble. Me parece espectacular poder correr mi propia CI y todos los beneficios que tiene y el aprendizaje que me otorgo. Pero aunque hay un web tree mejorando el cache de CI caché y la performance. Que quizá haga esta resource. Digo, research innecesaria. Creo que es necesario hacerlo. Que quiero decir. Tengo un flujo de una gente programming harness muy optimizado. Entonces hay muchos work trees en paralelo, creando PR y esperando que CI corra. Entonces Sería quizá una splitting. Splitting entre 4. CI Actions y GitHub Actions. Advantages. Y buena idea. Para mi workload de CI. O incluso un 100% switch towards GitHub Actions. Es decir, no sé si incluso es más lento o no. Pero ya que es la nube y es microsoft. Debería suponer que la CI correría muchísimo más rápido que mi PC. O quizás designar, como dije antes, algunos work trees para que tiren si hay en github y otros en 4. Ya que cuando está corriendo una CI, aunque haya múltiples, tienen que esperar la cola. Para los otros shops. Entonces no puedo tener processing impader. Entonces se puede lograr eso. O incluso se me acaba de ocurrir una idea. Sería buena idea desplegar dos o incluso tres instances de forge. Podríamos a través de desplegar dos o tres runners más de Forcheyo tener un procesamiento si hay en paralelo y mejorar mucho la performance y no depender de GitHub Actions. Analizar todo esto deeply, incluso tirar multi scouring research si es necesario, y dame la explicación final. Es muy importante resolver esta duda y mejorar la performance del clúster y la productividad."
- L2 (2026-11-19, decisión): split/switch GitHub descartado como autoritativo; host local primero sobre nube; ejecutar todo lo óptimo sin disrupcionar worktrees vivos.
- L3 (2026-11-19, k3d): "quiza spinear un k3d cluster para isolation es buena idea?" → No. Lane L2-L3 local per k3d-local-dev: docs/values-only → sin cluster; la cola corre en host vía podman socket, k3d no prueba wall time y consume los mismos 12 hilos. Sin Cilium/CNP en este slice, sin SOPS nuevo.
- L4 (2026-11-19, lane): `wt switch --create perf/ci-queue-cache --base forgejo/main` → worktree `~/workspaces/homelab.perf-ci-queue-cache` @3600e746d. Principal queda en main dirty, no se toca.
- L5 (2026-11-19, explore T2): job-level `if:` no lee `steps.*.outputs`; mover la expresión exige precompute job con `needs:` (+1 job, 5 checkouts fetch-depth 0). Solo adr-lint paga Setup antes del gate; diagrams/falsification ya lo tienen después; kr/tc sin Setup. T2 se revisa a fix mínimo sin precompute.
- L6 (2026-11-19, explore T3): `cache.s3.*` no existe en runner 13.2.0 (config.go: enabled/dir/host/port/proxy_port/external_server/actions_cache_url_override/secret); es docs Gitea. Buckets ADR-047 sin bucket CI; sin contract/ExternalSecret S3 para runner; pod sin `requires-s3` y CNP sin lane a rustfs. T3 se difiere; el ahorro real queda en [skip ci] + capacity medida.
