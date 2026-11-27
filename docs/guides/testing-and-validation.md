# Testing & Validation

Contract: **validation** proves manifests are correct *before* Flux reconciles;
**testing** proves the cluster behaves *after* it does. Different questions,
different runtimes, documented in one place so agents know what "done" requires.

Status vocabulary: **gate** (must pass, blocks progress), **signal** (report-only,
advisory), **planned** (agreed, not implemented).

## Validation layers (pre-reconcile)

Every layer runs without a cluster, except L6. Lower layers go green first —
upper layers SKIP what lower layers reject (see `scripts/validate-kustomize.sh`,
`scripts/validate-kubeconform.sh`).

| Layer | Question it answers | Tool | Status |
|---|---|---|---|
| L1 syntax | Is the YAML well-formed? | `yamllint` via `scripts/validate-yaml.sh` (Phase 1) | Signal (pilot closed GO) |
| L1 extended | Do Flux/Kustomize fields resolve against schemas? | `yayamlls` via `scripts/validate-yaml.sh` (Phase 2, [tracker](../../odd/tasks/yayamlls-layer1-pilot.md)) | Signal (pilot closed GO) |
| L2 render | Does every Kustomization build? | `kustomize build` via `scripts/validate-kustomize.sh` | Gate |
| L3 schema | Are rendered objects valid against their schemas? | `kubeconform` via `scripts/validate-kubeconform.sh` (gate); `flux-schema` via `scripts/validate-fluxschema.sh` (GO verdict, ecosystem-wired; cutover is a separate task, [tracker](../../odd/tasks/flux-schema-migration-pilot.md)) | Gate + signal |
| Policy | Are valid objects SANE (non-root, read-only FS, no `latest`)? | `kube-linter`, report-only pilot ([tracker](../../odd/tasks/kubelinter-policy-pilot.md)) | Signal |
| L6 server-side | What WOULD change if Flux reconciled now? | `flux diff` / server dry-run (needs kubeconfig; never runs blind in CI) | Planned |

Notes:

- **L2 has three outcomes, and the difference is the point.** PASS builds. FAIL is
  either a real render error or a `kustomization.yaml` whose content is a Flux
  Kustomization custom resource: that file shadows the kustomize config, can never be
  built or applied from its path, and says so instead of echoing kustomize's
  `unknown field "spec"`. SKIP (empty placeholder) is a file that declares no
  resources at all — 0 bytes or comments only — i.e. parking, reported and counted
  rather than silently passed.
- **Both validators carry their own gate step.** `scripts/validate-kustomize.sh` and
  `scripts/validate-kubeconform.sh` are policy surfaces in their own right (which file is
  parking, which failure is a placement error, which document is pre- or post-decryption),
  so each has a fixture harness in `tests/scripts/` that runs as a gate step in the same
  job, before the validator it guards. A rule regression is named there instead of
  surfacing as a confusing gate failure.
- **L3 validates post-SOPS, as Flux applies it.** A SOPS-encrypted manifest carries a
  top-level `sops:` envelope that FluxCD strips during reconcile
  (`spec.decryption.provider: sops`), so `scripts/validate-kubeconform.sh` removes it
  from the rendered bundle before schema validation. Stripping the envelope is not a
  blanket exclusion: SOPS-shaped secrets are the *required* shape on the alerting
  path (ADR-029, ADR-071), and a genuinely invalid object still fails `-strict`.
  **Known limit:** the strip is document-scoped, not layer-aware — it does not check
  that the document lives under a Kustomization with `spec.decryption` enabled, so a
  SOPS file misplaced into a non-decrypting layer (01-crds, 04-configs, flux-system)
  would pass here and only fail at reconcile. A layer-aware guard is an open
  follow-up, not part of #107.
- Policy lints source manifests and vendored charts, NOT the rendered bundle:
  `HelmRelease` objects are opaque until Flux renders them server-side.
- The hardening rules policy enforces live in
  [public-app-hardening-standard](public-app-hardening-standard.md) —
  the linter operationalizes that document, it does not invent rules.

## Testing (post-reconcile)

Smoke tests in `tests/` run against the live cluster. They prove behavior,
not correctness — validation above already proved that.

### Behavioral layer (L6) — the observability plane

Static gates cannot answer the two questions that decide whether the metrics
plane is actually alive: **is the target up**, and **did the data arrive**.
They are answered here, against the live cluster, never in CI (no kubeconfig,
no cluster access in any job — see `.forgejo/workflows/pr-gate.yaml`).

| Layer | Question it answers | How | Status |
|---|---|---|---|
| L6 targets | Which scrape jobs resolve zero targets, and which are DOWN? | `vmagent /targets` diffed against `tests/observability/expected-targets.yaml` | planned |
| L6 liveness | Is the target up and scraped? | `up{job="X"}` against the live VMSingle | planned |
| L6 pipeline | Is the remote-write queue draining? | `vm_persistentqueue_bytes_pending` | planned |
| L6 rules | Did an alert fire and reach the notifier? | a synthetic `ALERTS{...}` in VMSingle after injecting the trigger (box below) | planned |
| L6 backup | Did the snapshot land, and is it fresh? | snapshot object in `s3://athanor-backups/victoriametrics/`; `kube_cronjob_status_last_successful_time` | planned |

Status `planned` means the check is agreed and specified but has not yet
proven itself end to end.

**Verifying that a rule fires (measured once, 2026-11-16).** `vmalert`'s
`/api/v1/rules` is not reachable at a guessed hostname, and the practical ground
truth for "did it fire" is the `ALERTS` series in VMSingle — it is the same plane
dashboards read, and it carries `alertname` and `alertstate`. The recipe, which
does not require stopping the producer:

1. inject the condition the rule watches, as a **synthetic series carrying a
   distinguishing label** (`sim="true"`) so no notification can be mistaken for
   the real failure;
2. poll `ALERTS{alertname="<Rule>"}` until `alertstate` goes `pending` → `firing`,
   which also proves the `for:` clause;
3. remove the injected series and poll until the alert disappears — resolution is
   half the assertion and is the half that gets skipped.

Two traps, both measured. A synthetic file that declares an existing metric name
**must repeat the identical `# HELP` and `# TYPE`**, or client_golang rejects the
whole gather and nothing arrives (`docs/conventions/scrape-contract.md` §6). And
"no data" is not "not working": with a 30s scrape interval plus ingestion, a query
issued immediately after injecting will legitimately return nothing. A row is promoted to `signal` only after it has
produced a real verdict on a real reconcile; a row that cannot be run
reliably stays `planned` rather than being quietly dropped.

The L6 target diff is the acceptance gate for the scrape plane: zero
inventory jobs at `0/0`, and every remaining `DOWN` explained with a reason.
A job at `0/0` is a broken binding (see
[scrape-contract.md](../conventions/scrape-contract.md)); a job at `0/1` is a
reachable target that failed to answer.

**Pre-merge substitute.** Until a branch lands on `main`, Flux reconciles
`main` only and these questions are unanswerable for branch content. The
strongest available substitute is `kubectl apply --dry-run=server` of the
rendered overlay: it proves the API server accepts every object, and nothing
about behaviour. `flux diff` does not help here — it compares the cluster
against the Flux artifact of `main`, so it cannot see branch content.

### Gateway L7 datapath lane (pre-merge, k3d)

Everything above validates objects. The Gateway's own 2026-11-06 failure — every
route answering `503` after ~5s, one `ip rule` and one sysctl below any object
these layers read — is invisible to L1–L4 and to server dry-run, and it survived
a green PR gate ([postmortem](../research/postmortem-2026-11-06-gateway-mark-clobber.md),
[TIL](../til/2026-11-06-transparent-socket-mark-clobber.md)). The Gateway L7
pipeline covers that hole in three parts. Which hostname answers from which
backend is mapped in
[gateway-backends-hierarchy.md](gateway-backends-hierarchy.md).

| Part | Question it answers | Runs where | Status |
|---|---|---|---|
| Structural inventory | Does every route still attach to the listener and backend the inventory pins, and claim each hostname once? (It does not resolve Services: a dangling backend that matches the pin passes — this is a drift and duplicate gate, not an existence gate.) | `scripts/check-gateway-l7-map.py` against `tests/gateway-l7/expected-routes.yaml` — offline, no cluster, CI-runnable | specified, fixture-verified offline |
| Datapath repro | Does an HTTPS lane survive the mark-clobber class? | `scripts/gateway-l7-k3d-repro.sh mechanism` on lane A (`disposable-full`, Cilium at the live pin); fixtures in `tests/gateway-l7/k3d/` | mechanism verified in k3d (4-leg A/B, 2026-11-06); HTTP surface pending — see below |
| Paging signal | Is production dropping Envoy upstream replies right now? | `scripts/check-gateway-martians.sh` on the workstation: `in_martian_src` delta plus `src_valid_mark`, report-only | fixture-verified offline; cron install is human-owned |

The lane's verdict table refuses to call a 503 "reproduced" unless the kernel
counter moved **and** the trigger sysctl was set **and** the failure was slow:
a fast 4xx, or a 503 with zero martians, is a different bug. That refusal is
tested offline (`tests/gateway-l7/test-verdict.sh`) because CI has no cluster.

**Runtime prerequisite.** `k3d:up` fail-fasts unless the user can create
subcgroups under `/sys/fs/cgroup` (k3d's entrypoint helper and kubelet both need
it — see the k3d-local-dev skill, T3.4). On an OpenRC host with no systemd user
delegation the unblock is a one-time **host-root** action or an ephemeral rootful
podman socket (`doas rc-service podman-rootful-k3d start`, then
`DOCKER_HOST=unix:///run/podman-rootful/podman.sock`); both are human-executed, and
`preflight` prints the recipe and exits 1 rather than starting a cluster that
would roll back silently.

**Measured in k3d on 2026-11-06 (Cilium 1.20.4, rootful podman).** With the
trigger injected, the class reproduces at the datapath layer and the guard clears
it — four legs, one command: `svm=0`+transparent+mark connects with no martians;
`svm=1` on the same socket times out and `in_martian_src` jumps; the narrow guard
restores it; and the same `svm=1` on a **plain** socket still connects, which is
what proves transparency (not the mark alone) is the required property.

**Known limitation: the HTTP surface is not reachable in this lane yet.** With
host-network Gateway mode Cilium creates the gateway Service as type `NodePort`,
which drops the `l7-load-balancer` BPF entry — the entry then carries no proxy
port and no backend, the ClusterIP becomes non-routable and the nodePort answers
RST, so no request ever reaches Envoy. Proven by `cilium-dbg bpf lb list` and
`cilium-dbg envoy admin listeners` (the listener exists at `127.0.0.1:19801`;
nothing redirects into it). Until that is solved the lane proves the *mechanism*
(the kernel drop that produced the 503), not the HTTP code.

**What this lane never proves.** DNS and tunnel reachability, real certificates,
production policy state, and the live node's own sysctl writers — that is the
post-merge moment. And it replaces none of the layers above: a green datapath
lane with a red schema gate is still red.

### Post-merge verification of a cluster-wide Cilium policy change

Objects and lanes cannot answer whether a policy that just landed grants what it means
to grant on the live node: the new lane may be loaded and unused, or the datapath may
never take the path it names. Six steps, in order. Worked example:
[`odd/tasks/ccnp-dns-clusterip-lane.md`](../../odd/tasks/ccnp-dns-clusterip-lane.md) L18
(the DNS address lanes, merge `c5df5f20`).

1. **Prove the merge and the Flux revision.** `git branch -r --contains <sha>` for the
   merge, then the Flux Kustomization's applied revision — never from a caller's claim
   that it merged, and a reconciling Kustomization can still be on the old SHA (Flux
   picked the new one in ~40 s in the worked example).
2. **Read the live object.** `kubectl get ccnp <name> -o yaml` must show the new rule:
   the repository is not the cluster, and the reconciled object is the thing that
   decides grants.
3. **Validate the policy set.** `cilium-dbg preflight validate-cnp` — a GATE, not a
   signal; a green run on the live agent is evidence the policy compiled.
4. **Probe behaviour from a pre-existing pod**, never a fresh one unless the netshoot
   standard allows it (`docs/conventions/netshoot-probe-standard.md`, "Probe
   reliability": create from a manifest, wait for the phase, read logs; an empty read is
   never a negative measurement).
5. **Capture a bounded `cilium-dbg monitor --type policy-verdict` window** and count the
   denies inside the destination CIDR the change touches (~30 s was enough in the
   example). Zero denies proves the policy is not rejecting; zero destinations proves
   the lane is loaded and unused — safe and reserve — which is a different statement
   from proven.
6. **Read the endpoint policy map as the breadth proof**:
   `cilium-dbg bpf policy get <endpoint-id>` per affected endpoint lists the allowed
   peers and ports, closing over what a single probe can only sample (the only artifact
   that shows what an endpoint may do instead of inferring it from a timeout).

## Pre-PR testing contract (lane-local, never in CI)

Two lane-local pre-PR gates enforce `odd/tasks/testing-harness.md` S1 before
`pr create`. They are `behavioral`/`static` verifiers with lane-local status:
proven in worktree/k3d, never wired into `.forgejo/workflows/pr-gate.yaml`
(which is offline by charter), per `docs/conventions/verifier-registry.md`
rule 3 (exempt class) and rule 5 (this section is the rule-5 record).

| Gate | Verifier | Status |
|---|---|---|
| Envelope half (`conformance`, S1/S2/S3) | `scripts/check-testing-contract.sh` via `mise run testing:contract` — fixed seven-probe `k8s-envelope` checklist, fail-closed (`0 PASS \| 1 FAIL \| 2 INCOMPLETE \| 3 usage`); `CONFORMANCE_CLUSTER` declared by the lane, never discovered | lane-proven (worktree `INCOMPLETE 2 PASS/5 SKIP`, k3d is the only pre-merge `PASS` lane) |
| Plan half (`workload-conformance`, S4/S5) | `scripts/check-workload-plan.sh` via `mise run testing:workload` — `odd/<feat>/testing-plan.md` presence + filled shape (full phase, fetch/census/assertions/verdict complete, §6 fail-closed) | lane-proven (27-fixture RED/GREEN + `FILLED` shape) |

A third verifier, `tests/scripts/test-vaultwarden-live-verdicts.sh`, is a
**post-merge behavioral signal**, not a pre-PR gate: it needs a reconciled
workload and is registered as lane-local in `docs/conventions/verifier-registry.md`.
Its offline fixture (`tests/scripts/test-vaultwarden-live-verdicts-fixture.sh`)
proves the 0/1/2 exit contract with stubbed tools (3/3 paths PASS); the live
verdicts belong to `odd/vaultwarden/testing-plan.md`. It is never wired into
`.forgejo/workflows/pr-gate.yaml` and never becomes an eighth probe in
`testing:contract`.

## Storage Smoke Testing (Longhorn)

### The Objective
To verify that the Container Storage Interface (CSI) can successfully provision, attach, and mount block devices to a workload on a non-systemd (Artix) host.

### The Test Manifest (`tests/storage/longhorn-smoke-test.yaml`)
I utilize a "Pod + PVC" combination to test the full lifecycle of a volume:
1. **PVC Creation:** Triggers the Longhorn Provisioner.
2. **Pod Scheduling:** Triggers the Longhorn Attacher.
3. **Mounting:** Triggers the Longhorn CSI plugin to handle mount propagation.
4. **I/O Operation:** A shell loop writes timestamps to ensure the Data Plane is writable.

### Validation Commands
```bash
# 1. Verify Binding
kubectl get pvc smoke-test-pvc -n default

# 2. Verify I/O (The "Timestamp" Check)
kubectl exec storage-checker -n default -- cat /mnt/data/test.log
```
