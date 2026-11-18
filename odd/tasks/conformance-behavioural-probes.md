# conformance-behavioural-probes — cablear la mitad comportamental de P3/P5/P6/P7

El contrato de conformance declara 7 probes. P1/P2 son estáticos y corren en cualquier
worktree. P4 tiene comando comportamental (`scripts/zero-trust-smoke.sh`) y llega a PASS
en la lane k3d. P3/P5/P6/P7 declaran una lane pero **no tienen comando**: emiten
`behavioural half NOT WIRED` y no ejecutan nada aunque la lane se declare. Esta feature
los cablea, fija la baseline donde una aserción real sería roja hoy por deuda previa, y
documenta qué se puede y qué no se puede probar.

Status: Draft. Date: 2026-11-17.
Branch `feat/conformance-behavioural-probes` from `forgejo/main` `99f607f8d`.
Lane: `disposable-full` (P5/P7 exigen k3d; P3/P6 exigen live, sólo se ejercitan con
declaración explícita y quedan como evidencia de lane, no de CI).

## Specs

- **S1** "Los cinco props se están arreglando en algún world tree o es un hallazgo que encontramos ahora. Si es así, empezás a arreglarlo vos ahora de punta a punta." Check: los cuatro probes sin comando (P3/P5/P6/P7) tienen comando comportamental, lo ejecutan cuando su lane está declarada, y el veredicto de `mise run testing:contract` distingue `SKIP por lane ausente` de `NOT WIRED`.
- **S2** "P3/P5/P6 cluster-only sin equivalente offline (SKIP sin lane declarado); nunca promete verde sin cluster" (`odd/tasks/testing-harness.md`, S3, verbatim). Check: ningún probe comportamental inventa un veredicto sin cluster; sin lane declarada el resultado sigue siendo `SKIP` con la razón nombrada, y el veredicto global nunca es PASS sin la mitad de cluster.
- **S3** — regla del repo que gobierna el corte: una gate roja al momento del corte bloquea todos los PR. Check: ningún probe nuevo se cablea como GATE si su aserción es roja hoy por deuda previa; queda como SIGNAL con baseline grabada y condición de promoción escrita al lado.

## Tasks

- T1 [x] S1,S2 — P3 data-sources: comando comportamental live (VMSingle responde y tiene series de las lanes declaradas). Evidence: `scripts/lib/probe-p3-data-sources.sh`; PASS observado 52/53 lanes requeridas, 59 job labels, suma por job 90 == `count(up)` 90. Handoff: `odd/conformance-behavioural-probes/handoff/T1-T2.md`.
- T2 [x] S1,S2,S3 — P6 backup: comando comportamental live sin credenciales (`backups.longhorn.io` frescura), SIGNAL con baseline por la deuda de 42 volúmenes sin grupo. Evidence: `scripts/lib/probe-p6-backup-freshness.sh`; FAIL honesto 0/6 frescos, backup más nuevo 19.8d; baseline `tests/conformance/p6-backup-baseline.txt`. Corrección de medición: 40 de 46 volúmenes sin grupo, no 42.
- T3 [x] S1,S2 — P5 storage: comando comportamental k3d (PVC bindea, escribe, relee, borra) + mitad estática de las clases declaradas. Evidence: `scripts/lib/probe-p5-storage-bind.sh`; `bash -n` + shellcheck 0.11.0 limpios; rechaza el contexto vivo con exit 3 (verificado sin pipe). Happy path **nunca corrió**: no hubo lane. Clase `signal`.
- T4 [x] S1,S2 — P7 secrets: comando comportamental k3d (ExternalSecret Ready en la lane). Evidence: `scripts/lib/probe-p7-secrets-projection.sh`; enumera 36 ExternalSecret en 6 roots reconciliados; nunca lee un `Secret` ni `.data`; exit 3 contra el contexto vivo. Clase `signal` porque la lane no trae apps.
- T5 [x] S1 — integrar: tabla del runner (campo `class` gate|signal), `tests/conformance/README.md`, `verifier-registry.md` § "The behavioural gap", `workload-conformance-standard.md` §9. Evidence: `mise run testing:contract` offline → `PASS 2 | SKIP 5 | FAIL 0 | SIGNAL 0`; con `CONFORMANCE_CLUSTER=live` → `PASS 3 | SKIP 3 | SIGNAL 1`, P3 ejecuta de verdad, P6 señalizado.
- T6 [ ] S1,S2,S3 — ejercitar en lane y registrar veredictos honestos por probe. Evidence: **no ejecutado — no hay lane posible en esta sesión.** `k3d cluster create` falla (nodo sale en ~1s; podman rootless sin delegación de cgroup) y `mise/tasks/k3d/validate:64` documenta que el clúster efímero no trae apps. Queda abierto, con el estado `signal` como registro honesto.

## Log

- L1 (user, verbatim, 2026-11-17): "Los cinco props se están arreglando en algún world tree o es un hallazgo que encontramos ahora. Si es así, empezás a arreglarlo vos ahora de punta a punta."
- L2 (decision, 2026-11-17): no es un hallazgo nuevo. `odd/tasks/testing-harness.md` (PR #482, mergeado 2026-11-14) declaró estos probes como andamio a propósito, y su L7 registra el gap residual **aceptado por el humano**: "review fresca PR #482 acepta `testing:workload` INCOMPLETE (absent) como esperado... Gap residual aceptado por humano en este Log." P4 no está roto: exige k3d y `cluster-target-guard` rechazó correctamente el contexto live `athanor`.
- L3 (corrección, 2026-11-17): la afirmación previa del padre "5 de 7 probes son andamio muerto, `testing:contract` no puede llegar a PASS" era **inflada**. Preciso: P1/P2 estáticos corren; P4 está cableado y sólo necesita su lane; P3/P5/P6/P7 no tienen comando. La diferencia importa porque "necesita lane" y "no ejecuta nunca" son estados distintos y sólo el segundo es esta feature.
- L4 (evidence, 2026-11-18): T1/T2 cerrados por worker. P3 cableado y verde contra el clúster vivo (52/53 lanes requeridas; `victoria-metrics-operator` ausente, reportado no fatal). P6 cableado y **rojo honesto**: 0/6 volúmenes enrolados con backup fresco, backup más nuevo 19.8d, 40 volúmenes con sólo `default` y ningún job en ese grupo. Baseline + condición de promoción en `tests/conformance/p6-backup-baseline.txt`.
- L5 (decision, 2026-11-18): T5 — el runner gana un campo `class` (`gate`|`signal`) que gobierna sólo la mitad comportamental, y arregla un bug de vehículo: `CONFORMANCE_CLUSTER=live` habilitaba probes `k3d`, cuyos scripts llaman al cluster-target-guard y rechazan un contexto vivo por diseño. Declarar `live` y que P4 fallara por eso era culpar a la rama de un probe que nunca pudo correr. P6 es la única señal: su rojo es deuda previa de otra slice.
- L6 (evidence, 2026-11-18): T3/T4 cerrados por worker. Dos defectos encontrados y corregidos en el camino, ambos del mismo tipo — teardown que corre con el kubeconfig ambiente después de un rechazo del guard: el trap podía borrar un namespace del clúster vivo, y la lectura de "gone" sacaba conclusión de una API inalcanzable. Corregido: trap instalado sólo post-guard y gateado en `NS_CREATED`. Verificado por el padre: ambos scripts salen 3 contra el contexto `athanor`.
- L7 (decision, 2026-11-18): **P5 y P7 pasan a `signal`.** Regla adoptada: un probe cuyo happy path nunca corrió no puede ser gate, igual que un probe rojo por deuda ajena. P7 además no alcanza su propia precondición en la lane (sin apps → sin CRD de ESO), y dos `ExternalSecret` están sin sincronizar a propósito hasta adopción humana. Condiciones de promoción escritas junto a cada probe.
- L8 (corrección doc, 2026-11-18): `verifier-registry.md` afirmaba que la lane k3d es "the only place a pre-merge PASS is reachable". Es falso con la evidencia actual: `mise/tasks/k3d/validate:64` dice que el clúster efímero no trae apps, así que un probe con precondición de CRD sale 3 ahí. Corregido en el mismo commit. Un probe cableado y una lane capaz de probarlo son dos afirmaciones distintas.
