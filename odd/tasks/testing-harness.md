# testing-harness — contrato de testing pre-PR decoupled en dos ramas

Hace 1 mes y medio el testing solo funciona at demand y no hay ningun contrato de testing. Este feature crea ese contrato: una fase obligatoria antes del PR, separada en baseline agnostico (k8s-envelope) y plan workload-specific generado at runtime, con terminologia upstream mapeada.

Status: Draft. Date: 2026-11-14 (last Status change).

Branch `feat/testing-harness` from `forgejo/main` `c6c7f4b6`. Delivery: `single-pr`. Test runner: `bash + kustomize/kubeconform offline (L2/L3); k3d-local-dev para cluster`.
Lane: `disposable-full` (baseline debe probar en k3d porque CI no tiene cluster por `pr-gate.yaml:41`).

## Specs

- **S1** "SIEMPRE, antes de crear el PR, DEBE haber una fase de testing". Check: `scripts/check-testing-contract.sh` existe, es fail-closed, y el ODD doc de cada workload cita su veredicto pre-PR.
- **S2** 'debe existir un "testing baseline contract" que es agnostico a CUALQUIER deployment' + 'ese k8s envelope es el mismo testing independientemente de la naturaleza del workload' + 'Y esta directamente relacionado con workload-decision-review skill'. Check: checklist fijo derivado de `workload-decision-review` verdict table (k8s-envelope per `ubiquitous-language.md`).
- **S3** 'Testear el VMServiceScrape, el VMProbe, leer vmui y/o otras data sources que confirmen el testing. Testear la CNP de cilium y su network connectivity. Testear el storage, ya sea longhorn o local-path; testear su backup rustfs S3 o external cloud provider. Testear los secrets! bao payload, ExternalSecret contract, etc.' Check: P1/P2 static-only + P4/P7 mitad static offline; P3/P5/P6 cluster-only sin equivalente offline (SKIP sin lane declarado); nunca promete verde sin cluster.
- **S4** 'Lidarr necesita un testing diferente a authelia, pero no puedo vendorear una skill por los todos workloads que voy a desplegar'. Check: ningun archivo por-workload vendoreado en este feat; la rama especifica es runtime-generated.
- **S5** "crear un contrato estandarizado de un 'testing analisis' ANTES de cada ODD, o despues del ODD exec pero ANTES del PR create" + 'que el agente analize el workload, fetchee docs del engine, fetchee internet por best practices de testing de ese engine en particular, y que ahi, at runtime, cree el `testing plan` especifico para ese workload en particular' + 'que esta TOTALLY DECOUPLED from the `testing baseline contract`'. Check: plan vive en `odd/<feat>/testing-plan.md` separado, T0 skeleton + post-exec full via `fetch-stack`, cero asserts compartidos con baseline.
- **S6** 'Estas 2 `ramas` de testing deben terminar con un `terminology mapped` en el homelab-vocabulary. Y fetchea internet para saber si hay `objective & standardized terminology` already existent.' Decision 2026-11-14: upstream puro CNCF — `conformance` / `workload-conformance` (WG 2026-10-27), ISTQB `acceptance` como sinonimo de verdict, `smoke` NO usado para suites behavioral. Check: entradas en `ubiquitous-language.md` con refs.
- **S7** "'netshoot agentic skill' es relacionado, pero seguramente deba ser extendida luego de esta session". Check: este feat no toca `net-probe`; se deja follow-up explícito.

## Tasks

- T1 [x] S6 — vocabulary: `conformance` + `workload-conformance` en ubiquitous-language. Route: delegated (worker). Evidence: handoff odd/testing-harness/handoff/T1.md.
- T2 [x] S1,S2,S3 — baseline skeleton: `scripts/check-testing-contract.sh` + `tests/conformance/README.md`. Route: delegated (worker). Evidence: INCOMPLETE 2 PASS/5 SKIP/0 FAIL, bash -n rc=0.
- T3 [x] S4,S5 — workload-conformance runtime plan contract (standard + TEMPLATE). Route: delegated (worker). Evidence: handoff odd/testing-harness/handoff/T3.md.
- T4 [x] S7 — declarar net-probe fuera de alcance + follow-up. Route: inline. Evidence: no net-probe touch, no .forgejo diff.

## Log

- L1 (user, verbatim, 2026-11-14): "no, porque con el harness actual, hace 1 mes y medio que el testing solo funnciona at demand y no hay ningun contrato de testing. Vamos a crear ese contrato. la 'netshoot agentic skill' es relacionado, pero seguramente deba ser extendida luego de esta session y rationale. idea: SIEMPRE, antes de crear el PR, DEBE haber una fase de testing. pero, porque es complejo aplicarlo? porque debe existir un testing baseline contract que es agnostico a CUALQUIER deployment. Y esta directamente relacionado con workload-decision-review skill. porque, ya sea navidrome, jellyfin, linkding, audiobookshelf, miniflux, etc; TODOS necesitan un k8s envelope (busca este termino en el homelab docs y engram), y ese k8s envelope es el mismo testing independientemente de la naturaleza del workload. testear el VMServiceScrape, el VMProbe, leer vmui y/o otras data sources que confirmen el testing. Testear la CNP de cilium y su network connectivity. Testear el storage, ya sea longhorn o local-path; testear su backup rustfs S3 o external cloud provider. Testear los secrets! bao payload, ExternalSecret contract, etc. PERO, tambien se necesita testing individual. Lidarr necesita un testing diferente a authelia, pero no puedo vendorear una skill por los todos workloads que voy a desplegar. entonces, mi idea: crear un contrato estandarizado de un 'testing analisis' ANTES de cada ODD, o despues del ODD exec pero ANTES del PR create. que el agente analize el workload, fetchee docs del engine, fetchee internet por best practices de testing de ese engine en particular, y que ahi, at runtime, cree el 'testing plan' especifico para ese workload en particular. y que esta TOTALLY DECOUPLED from the 'testing baseline contract'."
- L2 (decision, 2026-11-14): terminologia upstream puro (conformance / workload-conformance), enforcement = CI offline + lane k3d pre-push (no cluster en CI por pr-gate.yaml:41), timing = T0 skeleton + post-exec full. Base forgejo/main c6c7f4b6. Worktree homelab.feat-testing-harness creado via wt switch -c.

- L3 (evidence, 2026-11-14): T1 done — conformance + workload-conformance proposed entries (85,92), schema 116 fields/29 terms, no dupes. T2 done — scripts/check-testing-contract.sh fail-closed + tests/conformance/README.md 7 probes, run exit 2 INCOMPLETE. Handoff: odd/testing-harness/handoff/T1.md. Commit: pendiente en este slice.

- L4 (evidence, 2026-11-14): T3 done — workload-conformance-standard.md (259L) + workload-plan-TEMPLATE.md (114L), fix-locus decoupling, T0 skeleton + post-exec full. Wiring done — mise testing:contract + verifier-registry row + lane order, run exit 2 INCOMPLETE (2 PASS/5 SKIP). T4 done — net-probe untouched, CI sin cluster intacto. Commit: slice 2.

- L5 (evidence, 2026-11-14): slice 3 done — scripts/check-workload-plan.sh (670L, RED 27 fixtures + GREEN filled shapes) + mise testing:workload + registry S4/S5 row + README pair + S9 un-staled. Pair run: contract INCOMPLETE 2/5/0 + workload INCOMPLETE (no plan on branch). Handoffs: plan-check.md, slice3-wiring.md. Commit: slice 3.

- L6 (delivery, 2026-11-14): pushed feat/testing-harness (3 commits, all G + Signed-off-by), base-integrity PASS vs forgejo/main. PR #482 https://forgejo.athanor.local/forgejo_admin/athanor/pulls/482 (type:feature). L2/L3 n/a (no manifests). Merge stays human after fresh-session review.

- L7 (decision, 2026-11-14): review fresca PR #482 acepta `testing:workload` INCOMPLETE (absent) como esperado en rama harness — no hay workload, no hay plan exigible. Correcciones review: four-of-seven + help P1/P2, S3 sincerado, gate plan-side endurecido (fetch/census/verdict completos), registry regla 3 con clase exenta lane-local, testing-and-validation.md documenta verifiers lane-local (regla 5). Gap residual aceptado por humano en este Log.
