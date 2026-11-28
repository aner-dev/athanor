# Host plane vs cluster — a session-bound daemon is never a cluster workload

**Rule.** If a piece of software cannot do its job without **a live user session** — a session bus, a
display server, an audio server, or input injection — it is **host configuration**, and it is not a
cluster workload. No amount of packaging changes that, because Kubernetes cannot own a session.

This is a *criterion*, not a decision about one tool. It exists so that the next candidate of this
class is answered in one reading instead of a re-audit.

## Why: the four boundaries a pod cannot cross

Every session-bound daemon needs some subset of these, and each one is a kernel-level boundary that a
container is *designed* to be on the wrong side of:

| Requirement | What it actually is | A pod has it? |
|---|---|---|
| Session bus | `/run/user/<uid>/bus`, created at interactive login | no |
| Display server | `/tmp/.X11-unix/X0` + `DISPLAY`, or a Wayland socket under `$XDG_RUNTIME_DIR` | no |
| Audio | PulseAudio/PipeWire socket scoped to the user session | no |
| Input injection | XTEST / `libei` / `/dev/uinput` — a privileged capability on its own | no |

To give a pod any of these you must mount host sockets, share the host network namespace for LAN
discovery (broadcast/multicast does not cross a pod netns), and usually grant device access. **At that
point the pod is a host process wearing a cluster identity**, which is strictly worse than a host
service: a host service can break the host, while this can break the host *and* talk to the cluster API
with a ServiceAccount attached.

## The ordering argument, which is the decisive one

A pod's lifecycle is owned by the kubelet. A session-bound daemon's lifecycle is owned by **whether a
human is logged in**.

Kubernetes has no way to express *"start after an interactive login on a machine the pod does not
own"*. A pod started at boot finds no bus and no display, and must retry until login — a supervised
retry loop pretending to be a service. systemd user units and `loginctl` express this natively; the
cluster cannot express it at all.

## What a pod would actually buy

On a **single-node** cluster: nothing. No scheduling flexibility, no horizontal scaling, no failover,
no rolling update that helps a per-session daemon. The only gain is declarative packaging.

The costs are concrete and this repo charges them:

1. **The activation contract.** Every app under `apps/` must carry its activation line in
   `apps/kustomization.yaml` and its route hosts in
   `docs/conventions/identity-plane-coverage.md`. A session-bound daemon serves **no HTTP route**, so
   there is no route to declare: the workload would exist to deploy nothing.
2. **No CNP subject.** `design-cilium-policy` and `namespace-contract` assume a peer with network
   intent. A daemon that discovers a phone by broadcast has no in-cluster peer to write policy for.
3. **Secret posture regression.** Device identity (pairing keys) would move from `~/.config/` into a
   PVC, which drags it into the storage lifecycle and backup lanes (ADR-131, ADR-152) — identity
   becoming a backup concern is a downgrade, not a feature.
4. **Blast radius inversion.** The precedent is recorded: a host daemon overwrote `/etc/resolv.conf`
   and took CoreDNS, cloudflared and headscale down
   (`.agents/skills/tailscale-enroll/SKILL.md:163`). A host config's blast radius is the host. A pod
   with host access and cluster identity has both.

## The test, for the next candidate

Ask in this order and stop at the first yes:

1. **Does it need a user session** (bus, display, audio, input)? → **host configuration**. Stop.
2. **Does it serve a cluster-facing surface** (an HTTP route, a Service, an in-cluster peer that
   policy must describe)? → it may be a workload; continue.
3. **Does it hold state that must survive the machine?** → workload, and its backup lane and
   lifecycle class must be decided explicitly (ADR-131, ADR-152).

A "no" to all three is a tool that belongs on the host with no daemon at all.

## Where host-plane configuration lives

**Not here.** This repo holds the **decision** and the **criterion**; the operational configuration
lives in its own SSOT:

| Artefact | Home |
|---|---|
| The decision (why this tool, with measurements) | this repo, `docs/adr/` |
| The criterion (this document) | this repo, `docs/conventions/` |
| Packages, units, autostart, dotfiles | chezmoi (`~/.local/share/chezmoi/`, the `dot_*` sources) |
| Host-plane execution plans and host ADRs | `~/sysadmin/odd/tasks/`, `~/sysadmin/docs/adr/` |
| Device identity and pairing keys | the user's `~/.config/<tool>/`, never Git, never OpenBao |

**Reference paths, never copy content.** A duplicate of a host config inside this repo rots the moment
the host moves — this repo has that precedent recorded for host-level agent configuration, and the same
failure applies here.

## Worked example

**KDE Connect** — ADR-156 §Deployment vehicle. It needs the session bus, the display server, per-user
audio and input injection; it serves no route; it holds no durable state beyond its device key. Test
answer: host configuration, deployed by chezmoi, executed by `~/sysadmin`, decided here.

## What would flip the rule

- **If the daemon stops needing a session** (a headless file-drop endpoint, a relay), it is a different
  program with a different shape, and it may well be a workload. That is a re-evaluation, not a
  loophole.
- **A multi-node cluster changes nothing.** The constraint is the session, not the node count. This is
  the part most likely to be forgotten: scaling out does not make a GUI daemon schedulable.

## Related

- ADR-156 (the worked example and its measurements)
- ADR-074 (`src/` is first-party code, never referenced by Flux) — a different lane for a different
  kind of "not a workload"
- `docs/conventions/implementation-lanes.md` — the lane taxonomy is cluster-scoped, and its absence of
  a host lane is this convention's corollary
- ADR-112 (host writes are human-gated), ADR-111 (provisioned credentials vs device identity)
