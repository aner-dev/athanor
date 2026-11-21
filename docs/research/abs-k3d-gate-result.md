# ABS metadata lane — disposable k3d gate result (blocked: host prerequisite)

**Status: BLOCKED — no cluster was created; no conformance gate ran; no PASS is claimed.**

Tracker: `odd/tasks/abs-metadata-enrichment.md` (read through `## Log` before work), T6/T7, S4/S6/S7.
Skill followed: `.agents/skills/k3d-local-dev/SKILL.md` (full file read before repository work).
Worktree: `/home/aner/workspaces/homelab.feat-abs-api-key-auth`.
Branch: `feat/abs-api-key-auth`; HEAD `e5319a648` (merge of `forgejo/main` into the slice branch).
Scope of the change this lane was asked to validate: **docs/data/scripts only** — two branch content commits
(`20384e45f`, `a09e7afa9`) touch documentation, the Tao title data fixture,
`scripts/abs-metadata-enrich.py`, its unit tests, the `spoken-library` skill text and a mise task.
There is **no manifest, no CiliumNetworkPolicy, no PVC and no secret-contract change** in this PR's diff.

Consequently, even had the lane run, this disposable cluster would prove **repo-wide render / CNP / SOPS
secret conformance on the slice branch (Flux reconciling the branch, not `main`)**. It would **not** prove
ABS applier behaviour: there is no ABS workload, API key or live library in the lane, and the applier's
behavioural evidence comes from the offline fake-API unit tests (`tests/scripts/test_abs_metadata_enrich.py`).
No claim about the applier's live effect may be derived from this lane.

## Run parameters (captured before any cluster operation)

| Field | Value |
| --- | --- |
| Started (UTC-03) | `2026-11-20T12:13:23-03:00` |
| Slug (house derivation used by `k3d:up`/`validate`/`down`) | `feat-abs-api-key-auth` |
| Intended cluster name | `feat-abs-api-key-auth` — **never created** |
| Dedicated kubeconfig (derived, never created) | `/home/aner/workspaces/homelab.feat-abs-api-key-auth/.k3d-feat-abs-api-key-auth.kubeconfig` |
| `DOCKER_HOST` / `DOCKER_SOCK` | `unix:///run/user/1000/podman/podman.sock` (rootless, as required) |
| Alternative cluster or default context used | none; `KUBECONFIG` was not exported to a live/prod file; no live cluster was read or written |

Slug note: the skill's shell one-liner
`git branch --show-current | tr '[:upper:]' '[_/]' | tr -cs 'a-z0-9-' '-' | cut -c1-32`
emits a trailing `-` here because `tr -cs` also translates the newline; the repo-owned tasks
(`mise/tasks/k3d/{up,validate,down}`) strip it, so the canonical, symmetric create/verify/delete name is
`feat-abs-api-key-auth`. The house tasks were used so teardown re-derives exactly the same name.
This discrepancy is recorded, not silently changed.

## Prerequisite (first, as the skill requires)

Command: `flux check --pre` (exit **0**), `2026-11-20T12:13:23-03:00`:

```text
► checking prerequisites
✗ flux 2.9.5 <2.10.1 (new CLI version is available, please upgrade)
✔ Kubernetes 1.34.5+k3s1 >=1.33.0-0
✔ prerequisites checks passed
```

The upgrade line is the CLI's advisory, not a failed prerequisite; the check ended with
`prerequisites checks passed` and exit 0. The pinned `flux2 2.9.5` from `mise.toml` was used.

## Cluster create — exact blocker

Command (house loop, foreground, `2026-11-20T12:13:38-03:00`):

```text
$ DOCKER_HOST=unix:///run/user/1000/podman/podman.sock DOCKER_SOCK=/run/user/1000/podman/podman.sock mise run k3d:up
[k3d:up] $ ~/workspaces/homelab.feat-abs-api-key-auth/mise/tasks/k3d/up
==> [k3d:up] Stage 1/6: kernel/BPF/cgroup prereqs
✔ [Kernel] 7.1.9 satisfies >= 5.4
✔ [BPFFS] eBPF filesystem mounted at /sys/fs/bpf
✔ [cgroups] cgroup v2 mounted at /sys/fs/cgroup
Error: /sys/fs/cgroup is not writable (no cgroup delegation for this session).
k3d nodes cannot start here; proceeding would hit k3d's silent rollback.
Unblock (host root, one time): delegate a cgroup leaf to your user
  (mkdir + chown <user> + enable cpu,cpuset,io,memory,pids in subtree_control),
  or run the loop against an ephemeral rootful podman socket.
See .agents/skills/k3d-local-dev/SKILL.md 'Host prerequisites'.
[k3d:up] ERROR task failed
up_exit=1
```

Independent probe confirming the same denial: `mkdir /sys/fs/cgroup/k3d-write-probe-28829` →
`Permission denied`. The k3d entrypoint's cgroupv2 helper needs that `mkdir`; the T3.4 finding in
`docs/til/k3d-agentic-harness-research.md` records that rootless kubelet flags make k3s itself start but
**do not** remove this k3d-entrypoint requirement on this host. The required rootless flags remain the
house-task defaults and were never bypassed.

The alternative rootful socket is not available: `ls -l /run/podman-rootful/podman.sock` →
`No such file or directory`. Starting it needs host root (`rc-service`/`systemctl start`), which the
operator's constraints for this loop forbid; one-time cgroup delegation also needs host root. Neither was
attempted. The rootless socket itself is healthy (`docker version` against it reported server `6.2.0`),
and disk was sufficient (28 GiB free on `/`, 3.6 GiB on `/tmp`, 14 GiB on `/dev/shm`).

The loop stopped here per the operator's instruction: an unavailable prerequisite is recorded, not worked
around with a different runtime, socket, cluster or hand-built verification.

## Gates and probes — not executed (no lane)

| Check | Result |
| --- | --- |
| Cilium 1.20.4 install + `cilium status --wait` | NOT RUN (no cluster) |
| Flux bootstrap from slice branch, `flux diff`, `flux reconcile source git flux-system` / `flux reconcile kustomization` | NOT RUN (no cluster; bootstrap auth was not tested because create failed first) |
| GATE: `cilium-dbg preflight validate-cnp` | NOT RUN (no cluster, no CNP admission evidence) |
| INFORMATIONAL: `cilium connectivity test --single-node` | NOT RUN; the 2 known platform failures were neither observed nor claimed |
| `SOPS` / `sops-age` decrypt | NOT RUN; no age key was read, derived, printed or written anywhere (repo, worktree, tmpfs) |
| `CONFORMANCE_CLUSTER=k3d mise run testing:contract` | NOT RUN — declaring a lane with no cluster would only produce a false red from the target guards; **no verdict, counts, PASS or INCOMPLETE may be inferred** |

No CNP/CCNP file in this PR changed, so no new policy needed validation; the gate's absence is still
recorded as missing evidence, not as a green result. No `junit` file, no probe pod, no PVC and no
ExternalSecret were created.

## Teardown status

Nothing was created, so there was nothing to delete.

- `k3d cluster list` (after the failed create, `2026-11-20T12:13:38-03:00`) → only the header
  `NAME   SERVERS   AGENTS   LOADBALANCER`; zero clusters.
- `ls -l .k3d-feat-abs-api-key-auth.kubeconfig` → `No such file or directory` (the dedicated kubeconfig
  was never written; the default kubeconfig and production context were never touched).
- `mise run k3d:down` was deliberately not run: it would target the same derived name, and there is no
  cluster of this session to remove. No pruning (`podman system prune`, `k3d image prune`, `--volumes`),
  no foreign/production cluster operation, no `sudo`, `rc-service` or `systemctl` command was run.
- Worktree status remained clean before and after the attempt; this evidence document is the only write.

## Unresolved question / unblock

The lane needs a host-root prerequisite that was outside this session's authorization: either a one-time
cgroup leaf delegation for the user, or an ephemeral rootful podman socket started by the human for the
duration of a new loop. Once the operator authorizes one of those explicitly, the same commands can be
re-run end to end (prereq → create → Cilium → Flux bootstrap from `feat/abs-api-key-auth` → GATE →
informational connectivity → `CONFORMANCE_CLUSTER=k3d mise run testing:contract` → evidence → teardown).
Until then the honest outcome is **blocked with no gate result**, not a pass and not an INCOMPLETE probe run.
