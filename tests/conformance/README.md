# tests/conformance — the k8s-envelope conformance checklist

Seven probes, one fixed list, every workload. This directory documents the
checklist that `scripts/check-testing-contract.sh` runs; the script is the
SSOT for what executes, this file is the SSOT for *why* each probe is in the
list and what its green does **not** mean.

Vocabulary: [`conformance`](../../docs/conventions/ubiquitous-language.md) is
the envelope half — chart vehicle renders, probes fire, CNP admits the declared
peers and nothing else, PVC binds, backup lands, ESO payload resolves. It is
identical for Navidrome, Jellyfin, Linkding and Lidarr because it never asserts
anything the application does. The application half is `workload-conformance`,
a plan generated at runtime per workload in `odd/<feat>/testing-plan.md`
(decoupled: **no assertion may appear in both**). Contract:
`odd/tasks/testing-harness.md` S1/S2/S3.

Nothing here is vendored per workload (S4): the list is invariable, and the
per-workload branch is generated at plan time.

## Running it

```sh
scripts/check-testing-contract.sh            # CONFORMANCE_CLUSTER defaults to none
CONFORMANCE_CLUSTER=k3d scripts/check-testing-contract.sh   # inside the k3d lane
```

Or through the mise tasks, which are thin wrappers on the same scripts (arguments
go after `--`; exit codes propagate unchanged):

```sh
mise run testing:contract        # the envelope half, same runner, cluster declared by the lane
mise run testing:workload        # the plan half: odd/*/testing-plan.md, no cluster at all
```

**A pre-PR testing verdict is the pair** — the envelope runner
(`testing:contract`, this checklist) **plus** the plan checker
(`testing:workload`, the workload-conformance plan). Neither half is the phase:
the envelope proves every workload's plumbing and never that an application
behaves; the plan proves an application-shaped plan exists and is filled and
never that its commands run. `INCOMPLETE` on either side (exit 2)
is a gap the human resolves before `pr create`.

| Exit | Verdict | Meaning |
|---|---|---|
| 0 | `PASS` | all seven probes ran and passed — **requires a cluster**, so it is unreachable offline by construction |
| 1 | `FAIL` | a precondition or a probe failed; never silently |
| 2 | `INCOMPLETE` | no failures, but at least one probe needs a cluster and did not run |
| 3 | usage | unknown argument or unknown `CONFORMANCE_CLUSTER` value |

`INCOMPLETE` is **not** a pass. A pre-PR testing verdict is never `PASS` without
the cluster half: fail-closed is the contract (`S1` — *siempre, antes de crear
el PR, debe haber una fase de testing*), and a probe that cannot run is never
counted as green.

The runner performs **zero cluster reads and zero applies**, and never looks for
a cluster on its own: `CONFORMANCE_CLUSTER=none|k3d|live` is *declared* by the
lane runner. Per `AGENTS.md` the k3d disposable lane is the pre-merge vehicle;
`live` exists only for the two questions whose evidence is a wall-clock fact
about the running system (data arrival, backup freshness —
`docs/conventions/verifier-registry.md` § "The behavioural gap").

## The seven probes

`needs` names the smallest vehicle that could prove the behavioural half;
`static` means it is fully decidable from the repo today. A probe with a static
command runs it every time — a static FAIL is a FAIL even when the cluster half
will also SKIP.

| # | Probe | needs | Static command | A PASS proves | A PASS cannot prove |
|---|---|---|---|---|---|
| P1 | `vmservicescrape` | static | `bash scripts/check-scrape-labels.sh` | every VMAgent/VMAlert discovery selector matches ≥1 object, every lane label resolves to exactly its lane, and each `VM*Scrape` kind agrees with its lane key | that a target is up or scraped; chart-owned Services stay `UNKNOWN` |
| P2 | `vmprobe` | static | `python3 tests/observability/test_expected_targets_wiring.py` | every repo-owned inventory entry (probe jobs included) is reachable from a reconciled root and names the object it promises | that the probe fires or the endpoint answers |
| P3 | `data-sources` | live | — | VMSingle holds the series and vmui (or another data source) reads them back | no offline claim at all: data arrival has no static equivalent |
| P4 | `cnp-connectivity` | k3d | `bash scripts/check-namespaces.sh` | every long-form CNP/CCNP selector key exists on a namespace (dead-selector guard) and every capability label has a consumer | that a packet is admitted or dropped — that is `tests/network/zero-trust-smoke.sh` on the lane |
| P5 | `storage` | k3d | — | a PVC on the class the workloads actually use binds and survives a write (`longhorn-strict-local`, not bare `longhorn`) | no offline claim at all: a bound PVC is a scheduler plus CSI outcome |
| P6 | `backup` | live | — | the snapshot landed in the bucket (`athanor-backups`, or an external provider) and is fresh | no offline claim at all: freshness is a wall-clock fact about a remote object |
| P7 | `secrets` | k3d | `bash scripts/validate-secrets-contract.sh` | contract, manifests and naming agree, the in-cluster audit script is valid sh, and the contract still renders — **names only, never values** | that OpenBao serves the payload and the `ExternalSecret` projects it into the cluster |

Presence of the two pinned inventories is a *precondition*, not a probe, because
a probe with nothing to diff against would report a vacuous green:
`tests/observability/expected-targets.yaml` (scrape plane, `jobs:`) and
`tests/gateway-l7/expected-routes.yaml` (L7 routes, `routes:`). Both are checked
for presence, non-emptiness and their top-level block.

Likewise, L2/L3 presence is a precondition (`kustomize` + `scripts/validate-kustomize.sh`,
`kubeconform` + `scripts/validate-kubeconform.sh`): the envelope cannot be
judged without the layers that already gate its manifests.

## Current state (deliberate)

The static halves of P1, P2, P4 and P7 are wired. The behavioural halves of P4,
P5, P7 and the whole of P3 and P6 are declared but **not wired** in this slice —
even with `CONFORMANCE_CLUSTER=k3d|live` they SKIP, saying so. That is why the
runner cannot reach `PASS` today: the skeleton ships the fail-closed envelope
and the fixed checklist, and each behavioural command lands in its own slice.
Do not read a wired static half as the full conformance verdict.

`workload-decision-review` supplies the checklist's origin (its verdict table is
the envelope census), and a lane handler such as the net-probe/netshoot skill may
execute one probe's command — neither is the contract, and neither replaces it.
