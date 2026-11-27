---
name: k3d-local-dev
description: "Trigger: local k8s, local cluster, k3d, disposable validation cluster, pre-merge validation, local dev environment, cilium validate, flux local dev. Runs the disposable K3D local validation loop for pre-merge Kubernetes changes."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.1"
---

## Activation Contract

Use when validating Kubernetes changes pre-merge against a disposable cluster (K3D) with Flux, Cilium and SOPS.

Do not use for production cluster work or one-off debugging.

## Isolation model

Two Flux control planes, never crossing: prod Flux reconciles `forgejo/main`
only and never sees branch content (`flux diff` compares the cluster against
the `main` artifact, so it cannot see branch content — use the loop below
instead); each validation cluster runs its own ephemeral Flux that reconciles
the slice branch only (`GitRepository` `spec.ref.branch` = slice branch) on a
dedicated kubeconfig derived from the branch slug that aborts when missing
(never the default context, never prod). K3D is not "Flux doesn't reconcile" —
it is Flux reconciling the branch, decoupled from prod. What the loop proves:
render, schema, CNP dry-run, SOPS decrypt, branch reconciliation. What it never
proves: main-only state (Gateway listeners materialised from `main`), prod-only
state (DNS/tunnel, S3, Longhorn data, single-node limits) — that is the
post-merge third moment (`worktree-workflow.md` §6), not a fix round.

## Hard Rules

- Never run a cluster lifecycle outside a disposable validation loop without session/worktree authorization (S8: human creates worktree + authorizes session; privileged `rc-service`/`systemctl start` stays human-executed, agent never runs sudo).
- Work inside the assigned worktree; never use native `git worktree`.
- Base new slices from verified `forgejo/main`; stack parent-first via `--base=@`.
- Prerequisites (pins from T3.1): k3d 5.9.0, cilium-cli 0.19.7 (for cilium 1.20.4 chart), flux2 2.9.5 repo-pinned, rage 0.12.1, Docker-compatible socket podman-first: `DOCKER_HOST=unix://$XDG_RUNTIME_DIR/podman/podman.sock`. Host cgroup delegation (root, one time) or ephemeral rootful socket per validation run — `up` fail-fasts with the recipe when the hierarchy isn't writable (T3.4: k3d entrypoint cgroupv2 helper + kubelet need subcgroup creation); see TIL 'Hallazgo T3.4'. The Cilium version tracks the live GitOps pin (`infrastructure/controllers/core/networking/cilium/base/repository-oci.yaml` tag) — parity matters: a lane that validates a different Cilium than production proves the wrong datapath. The `cilium connectivity test` baseline (77/79, 2 known platform failures) was measured on 1.20.3 and is unverified on the current pin — re-measure before treating it as a floor.
- Reconcile, never manual apply: the slice branch itself is the test branch (`GitRepository` `ref.branch`); validate via `flux diff` then `flux reconcile`.
- **Policy on ClusterIP is not trustworthy in this lane (measured 2026-11-13, ODD `k3d-dns-clusterip-parity`).** In the k3d node, no pod→ClusterIP connection is translated at the socket before the L3 policy check: every `policy-verdict` for a kube-dns ClusterIP destination reads `remote ID world, match none`, in tunnel and in native mode, and for TCP as well as UDP, while the same port against the CoreDNS **endpoint IP** reads `allow L3-L4`. The live cluster does the opposite — 115 s of live `policy-verdict` showed 0 flows whose destination was any `10.43.x` ClusterIP and 0 `:53` denials, i.e. production translates pre-policy. Practical rule: **never conclude from this lane that a CNP covering (or missing) a ClusterIP access is correct or broken.** Assert such a rule against the endpoint IP (a probe pod with `dnsPolicy: None` + `dnsConfig.nameservers: [<endpoint IP>]` measures the L3-L4 rule), or defer to the post-merge moment. Root cause is not routing: `bpf.tproxy`, `bpf.masquerade`, `hostLegacyRouting=false` and `bpf.lbExternalClusterIP` were enabled one by one and the deny never moved; the agent logs `Failed to setup socket load-balancing … no valid cgroup path provider found`.
- **Native-routing installs need `ipv4NativeRoutingCIDR`.** Mirroring the live values (`routingMode=native`, `autoDirectNodeRoutes`, `devices=eth0`, `enableIPv4Masquerade`) aborts with `ipv4NativeRoutingCIDR must be set when routingMode is native` unless `--set ipv4NativeRoutingCIDR=10.42.0.0/16` (and, for a matching pod CIDR, `--set ipam.operator.clusterPoolIPv4PodCIDRList='{10.42.0.0/16}' --set ipam.operator.clusterPoolIPv4MaskSize=16`) is passed too.
- SOPS age key lives in env/tmpfs only; never a repo file, never a worktree copy.

## Decision Gates

| Situation | Action |
| --- | --- |
| Cilium CNPs to validate | `cilium-dbg preflight validate-cnp` (= the GATE, must be green); `cilium connectivity test` full suite stays INFORMATIONAL — the 2 known platform failures (`no-policies/pod-to-hostport` exit 7 → 10.89.0.3:4000; `allow-all-except-world/pod-to-service` timeout; upstreams `cilium/cilium#41979`, `cilium-cli#399`) do not fail the lane (S6) |
| SOPS secrets to decrypt | `kubectl -n flux-system create secret generic sops-age --from-file=age.agekey=/dev/shm/age.agekey`; Kustomization `spec.decryption.secretRef.name: sops-age` |
| Parallel instant clusters (ceiling N=3, S8) | At most 3 concurrent instant clusters: distinct branch slugs (distinct `<slug>-inst` names + kubeconfigs), heated daemon storage; verify isolation via `k3d cluster list` + kubeconfig separation. Ceiling experiment (wall-time/isolation per N=1/2/3) is human-gated — record results in the feature doc, do not invent them. The ceiling itself is enforced by the create guard in `up`/`instant` (refuse at >= 3 live clusters unless `K3D_ALLOW_OVER_CEILING=1`, record why). |
| Flux source branch | Slice branch itself as test branch via GitRepository `ref.branch` |
| kube-proxy-free variant | `cilium install` with `kubeProxyReplacement=true`, `ipam.operator.clusterPoolIPv4PodCIDRList` |
| A CNP rule whose peer is a Service ClusterIP (DNS to kube-dns, backend access via ClusterIP) | **Not validatable in this lane** — the node never translates pod→ClusterIP pre-policy, so the verdict reads `world, match none` regardless of the policy. Measure the endpoint IP instead (see Hard Rules), or defer to post-merge |
| Lane routing (S4: coordinator classifies per diff, records `lane:` in feature doc) | docs/values-only → L2-L3 local (no cluster); app manifests → instant bare-k3s lane (S2/S5, flannel default, no Cilium); CNP/network/Flux-structure → disposable-full (S6); live cluster → post-merge single-writer only |
| k3d cannot start for an environmental reason (e.g. no delegated cgroup controllers) | **Never report the lane green.** A disposable container proof is acceptable only for the claims it can actually make (CLI acceptance, listener, forwarding); the tracker/handoff must record the failed lane, the substitute, exact evidence and reduced coverage. Re-run the real lane when the host prerequisite is fixed |
| A chart value that changes an `initContainer` or the chart's startup script | **Never** L2/L3 local: run the command with the pinned image in a throwaway container, then this lane when it touches DNS/TLS/egress/policy, and read the init container's log — the render cannot fail on a rejected flag (`docs/conventions/chart-vehicle.md` rule 4, `docs/til/2026-11-13-init-cli-render-vs-runtime.md`) |
| Proof requires a pod to REACH a Cilium Gateway (startup CLI dialling an internal VIP, egress to a Gateway listener) | **Out of this lane's reach: this lane installs Cilium but no Cilium Gateway**, so render, CLI acceptance and `cilium-dbg preflight validate-cnp` are the ceiling. The verdict needs a labelled probe pod against the real Gateway (`cilium-dbg policy trace` for the identity); say so before promising a k3d sign-off — `docs/til/2026-11-13-no-pod-route-to-internal-gateway.md` |
| k3d validation as CI-loop step | Session/worktree-authorized escalation only — never auto-spin a cluster; per-run human gate removed (S8: persistent rootful socket on distinct path, started manually per session). Teardown is agent-owned on the same terms (Execution Steps §6). Conditional on T3.4 outcome: CNP validation green, 2 known platform connectivity failures (ODD L31-L32). Cites S4. |

## Instant lane (S2/S5: app manifests, bare k3s + flannel default)

Per-worktree ephemeral cluster for app-manifest validation — NOT for CNP/network/Flux-structure (those stay disposable-full). Coordinator classifies per diff and records `lane: instant` in the feature doc.

- Cluster: `mise run k3d:instant` creates `<slug>-inst` (slug derived identically to `up`/`down`/`validate`, re-truncated to 32; dedicated kubeconfig `.k3d-<slug>-instant.kubeconfig`, never default context). Flannel default ON (no-CNI kills `exec`/probes); no Cilium install, no Flux bootstrap. Teardown follows the same rule as disposable-full (Execution Steps §6: agent-owned once the result is captured, slug matches the branch, no peer session in that cluster): `mise run k3d:instant-down` (or `k3d:instant down`); verify with `k3d cluster list`.
- Validate: `kubectl apply --dry-run=server -f <app-manifests>` + `kubeconform -strict -summary` + smoke probe (`kubectl run` busybox + `kubectl wait` + delete). `dry-run=server` needs referenced namespaces to exist — create them first (same rule as disposable-full stage 3).
- Coexistence: instant (`<slug>-inst`) and disposable-full (`<slug>`) use different names + kubeconfigs and can run side by side; ceiling N=3 concurrent instant clusters (S8), enforced by the create guard.
- Environmental failure: if the instant server exits before Ready because cgroup controllers are not delegated, record the failed command and evidence, use a disposable container proof only for CLI/listener/forwarding claims, and state the reduced coverage in the tracker (Decision Gates).

## Execution Steps

0. Anti-typo prelude (class L32): derive KUBECONFIG from the slug path (never self-export `$KUBECONFIG`); `up`/`validate` echo `KUBECONFIG` + `DOCKER_HOST` + `ls -l` the socket before the run and abort on empty/glob-fail. The dedicated file is the only valid target (S4(b)).

1. Prerequisite first: `flux check --pre`.
1. Derive ephemeral name from branch slug (sanitize lowercase, truncate, e.g. 32 chars): `SLUG=$(git branch --show-current | tr '[:upper:]' '[_/]' | tr -cs 'a-z0-9-' '-' | cut -c1-32)`; use a dedicated file `export K3D_KUBECONFIG="${MISE_CONFIG_ROOT:-$PWD}/.k3d-${SLUG}.kubeconfig"` (instant lane: `.k3d-${SLUG}-instant.kubeconfig`; the matching `down` removes it with the cluster), never switch the default context. Create: `k3d cluster create "$SLUG" --image rancher/k3s:v1.34.5-k3s1 --no-lb --k3s-arg '--disable=traefik@server:*' --k3s-arg '--disable=servicelb@server:*' --k3s-arg '--disable-network-policy@server:*' --k3s-arg '--flannel-backend=none@server:*'`. Kube-proxy-free variant adds `--k3s-arg '--disable-kube-proxy@server:*'`. Rootless-podman compat (T3.4 probe16-proven, no cgroup delegation here): `export DOCKER_SOCK="$XDG_RUNTIME_DIR/podman/podman.sock"` (k3d-tools mount source; without it create fails on missing /var/run/docker.sock) + `--k3s-arg '--kubelet-arg=feature-gates=KubeletInUserNamespace=true@server:*' --k3s-arg '--kubelet-arg=cgroups-per-qos=false@server:*' --k3s-arg '--kubelet-arg=enforce-node-allocatable=@server:*'` (else kubelet dies on /dev/kmsg + kubepods mkdir and k3s shuts down ~7s in).
2. Install Cilium (was missing, now required before Flux): `cilium install --version 1.20.4 --set cluster.name="$SLUG" --set k8sServiceHost=127.0.0.1 --set k8sServicePort=6443` (explicit name: the kube-context `k3d-<slug>` exceeds Cilium's 32-char cluster-name limit; explicit API endpoint: auto-detect bakes the external k3d URL, unreachable in-cluster → operator CrashLoop — all cilium pods are hostNetwork so node loopback 127.0.0.1:6443 is valid and cert-covered; kube-proxy-free adds `--set kubeProxyReplacement=true --set ipam.operator.clusterPoolIPv4PodCIDRList="10.42.0.0/16"`), then `cilium status --wait`.
3. Bootstrap Flux from the slice branch itself as test branch: `flux bootstrap git --url="$REPO_URL" --branch="$SLICE_BRANCH" --path="$CLUSTER_PATH"` (or GitRepository with `spec.ref.branch` set to the slice branch). Reconcile, never manual apply: `flux diff kustomization "$KS_NAME"`, then `flux reconcile source git flux-system && flux reconcile kustomization "$KS_NAME" --with-source`.
4. Validate: `cilium-dbg preflight validate-cnp` when provisioned, else `kubectl apply --dry-run=server -f <cnp-files>` (cilium-dbg has no mise pin; T3.4 finding), then `cilium connectivity test`. Server-side dry-run needs referenced namespaces to exist: validate creates them from the CNPs first (ephemeral cluster ships no apps; files without `namespace:` land in `default`).
5. Suite signal defaults (the full suite stays INFORMATIONAL — never a gate; these flags buy signal per minute instead of burning it): `--single-node` on single-node k3d (skips multi-node waits); exclude tests the env cannot pass (`--test '!/pod-to-world'` with no external egress; the 2 known platform failures stay informational); always `--junit-file <file>` (+ `--junit-property` context) for per-test timings; `--verbose` to a file, never piped through `tail` (buffering hides progress — the empty-log incident of 2026-11-03).
5. SOPS key via env/tmpfs (derived with `rage-keygen -y`, never a repo file, never a worktree copy): `rage-keygen -y "$AGE_PUBKEY_FILE" > /dev/shm/age.agekey` (or key from env), then `kubectl -n flux-system create secret generic sops-age --from-file=age.agekey=/dev/shm/age.agekey`; Kustomization `spec.decryption.secretRef.name: sops-age`.
6. Teardown — **agent-owned, once the evidence is out of the cluster**. The whole lifecycle of a cluster this session created belongs to the agent: `up`, `validate`, `down`. That is the same posture as step 1's spin ("per-run human gate removed"), applied to both ends; asking before `destroy` while creating without asking was the asymmetry this rule removes. Three preconditions, all cheap to check, and all of them about what deletion costs rather than about deletion being scary:
   - (a) the slug matches the current branch — `k3d:down` re-derives it exactly as `up` does, so a mismatch is a bug, not a judgement call;
   - (b) the result is already written down **before** the delete — feature-doc log, PR body, or handoff. The cluster is disposable; the state it holds at delete time is the only thing `down` destroys (an unread CrashLoop, a half-finished `validate`, a datapath observation);
   - (c) no other worktree owns that cluster — `k3d cluster list` shows no other `<slug>` a peer session is working in.

   `--dry-run` deletes nothing and needs no precondition. Two things still ask, always: **pruning** (`podman system prune`, `k3d image prune`, `--volumes`) and **any cluster this session did not create**. Then: `mise run k3d:down` (or `k3d cluster delete "$SLUG"`), verify with `k3d cluster list`. The matching `down` also removes the dedicated kubeconfig file (same derivation as `up`). Residual-prune note stays manual: only if stale k3d volumes remain.

## Output Contract

Return: cluster name, branch validated, gate results, teardown status.

## References

- `docs/til/k3d-agentic-harness-research.md`
- [2026-11-16-mise-cluster-target.md](../../../docs/til/2026-11-16-mise-cluster-target.md) — why a lane run must never inherit a live kubeconfig, and the declared-target / shared-guard / SIGNAL contract that keeps it that way
- `docs/conventions/worktrunk-standard.md`
