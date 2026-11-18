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
| P3 | `data-sources` | live | — | VMSingle answers, holds series for the lanes the inventory declares, and its per-job series sum to its own total (`scripts/lib/probe-p3-data-sources.sh`) | no offline claim at all: data arrival has no static equivalent |
| P4 | `cnp-connectivity` | k3d | `bash scripts/check-namespaces.sh` | every long-form CNP/CCNP selector key exists on a namespace (dead-selector guard) and every capability label has a consumer | that a packet is admitted or dropped — that is `tests/network/zero-trust-smoke.sh` on the lane |
| P5 | `storage` | k3d | — | a PVC on the class the **lane** provides binds, takes a write, reads it back and is cleaned up (`scripts/lib/probe-p5-storage-bind.sh`) | that `longhorn-strict-local` binds on the real node: the lane class is not the live class, and a bound PVC is a scheduler plus CSI outcome |
| P6 | `backup` | live | — | every volume actually **enrolled** in a `RecurringJob` group holds a `Completed` backup inside that job's own cadence window (`scripts/lib/probe-p6-backup-freshness.sh`) | that the bytes reached the object store — this reads Longhorn's records, never the bucket — nor anything about volumes enrolled in a group no job targets |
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

Every probe now has a behavioural command. `CONFORMANCE_CLUSTER=live` does **not**
satisfy a k3d probe: the vehicles are distinct, and the k3d scripts refuse a live
context by design. Which k3d lane you use decides what can pass — measured
2026-11-18 on rootful podman:

| Probe | `k3d:instant` (bare k3s) | `k3d:up` (Cilium) |
|---|---|---|
| P1, P2 | PASS | PASS |
| P4 `cnp-connectivity` | **FAIL** — `no cilium agent DaemonSet`; the vehicle is wrong, not the policy | **PASS** — every CNP/CCNP compiled and was admitted by the agent |
| P5 `storage` | PASS (6/6) | PASS |
| P7 `secrets` | signal | signal — no lane bootstraps Flux into apps, so there is no ESO CRD |
| P3, P6 | SKIP (live) | SKIP (live) |

**Run the contract only after the lane is ready.** Called 8 seconds after
`k3d:up`, while the node is still `NotReady`, P4 reports a spurious `FAIL`
because the cilium DaemonSet has not rolled out yet. `mise run k3d:validate`
waits on `cilium status --wait`; run it first, or the green you get is a lie in
the other direction.

### `gate` vs `signal`

The checklist has a fourth field per row: `class`, `gate` (default) or `signal`.
It governs the **behavioural** half only.

- A **gate** that fails fails the run (`FAIL`, exit 1).
- A **signal** that fails prints `SIGNAL`, is named in the verdict line, and does
  not change the exit code. A signal is never a pass.

A row may be a signal only when its red is debt another slice owns, or when its
happy path has never run. **Two rows are signals today**, each with a written
promotion condition:

| Probe | Why a signal | Promoted when |
|---|---|---|
| P6 `backup` | measures 0 fresh backups over the volumes enrolled in a job group — prior debt, captured in `tests/conformance/p6-backup-baseline.txt` | the volumes are enrolled and one backup cycle completes |
| P7 `secrets` | the ephemeral lane ships **no apps** (`mise/tasks/k3d/validate`: Flux is installed but never bootstrapped), so the ESO CRD is absent and the probe exits 3 at its precondition; two `ExternalSecret`s are also intentionally un-synced until human adoption | the lane bootstraps Flux and the apps, and the two un-synced secrets are adopted |

**P5 is a gate as of 2026-11-18**: run against a real disposable lane it passed all
six steps — `local-path` present, PVC Bound, 27 bytes written, read back byte for
byte from a second pod, every object removed. It was a signal only while its
happy path had never executed, and that period is over.

**A probe whose happy path has never run is not a gate.** Wiring one as a gate
would turn every PR in the repo red for a defect none of them introduced
(`AGENTS.md`: a gate red at cut time blocks every PR). A signal is the honest
state between "declared" and "proven".

A green static half is not the conformance verdict. The behavioural half is the
verdict, and a SKIP is a gap, never a pass.

`workload-decision-review` supplies the checklist's origin (its verdict table is
the envelope census), and a lane handler such as the net-probe/netshoot skill may
execute one probe's command — neither is the contract, and neither replaces it.
