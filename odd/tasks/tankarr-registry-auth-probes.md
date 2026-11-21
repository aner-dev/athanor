# ODD: tankarr-registry-auth-probes — durable risk probe

Status: Active. Date: 2026-11-21 (lane opened; last Status change).
Branch `test/tankarr-closeout-gaps`. Base: `forgejo/main@6a23777a1`.
Lane: L2-L3 local. Delivery: test-only follow-up to PR #784; no workload, no contract, no vault write.

## Specs

- **S1**: `agrega todo` — add the durable probe proposed by the independent verifier for the registry credential chain.
- **S2**: `abrilo` — open the PR against `forgejo` from this lane.
- **S3**: `ejecuta` — run the probe and the applicable checks, reporting exact verdicts.

## Tasks

- T1 (S1): add `tests/scripts/test-tankarr-registry-no-secret-material.sh`, covering FORMA-only contract, `remoteRef`-only ESO and no literal credential in the tracker. Route: inline.
- T2 (S3): replay the probe plus the three PR #784 suites and the contract gate. Route: parent.
- T3 (S2): signed commit, push, PR. Route: parent.

## Log

- L1: usuario 2026-11-21: "agrega todo, abrilo, ejecuta".
- L2: origen — verificación independiente post-merge (`gentle-ai-verify`, `Risk: item 2`) entregó el probe duradero como recomendación; verificado PASS en `e238741` y RED al inyectar `value: DUMMY` en el contrato en copia scratch. No se agregó en #784 porque el lane ya estaba mergeado.
- L3: `mise run testing:workload` sigue `INCOMPLETE (absent)`: este lane no despliega workload y el template exige un plan `post-exec full` con superficie de aplicación; fabricar uno para pintar el gate verde sería una falsificación. Se reporta como gap, no se rellena.
- L4: `mise run testing:contract` sigue `INCOMPLETE`: 5 probes requieren lane `k3d|live` declarado; el slice es test-only y no declara ese lane.
