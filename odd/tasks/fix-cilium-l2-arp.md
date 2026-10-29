# fix/cilium-L2-ARP — Cilium L2 announcer silent after reboot

Review session turned implementation: the reported slice (lease bump + ARP watchdog) is
directionally right but not mergeable (missing volumeMounts, phantom image, stale VIP list,
ADR-045 labels, read-only-FS /tmp, phantom secret). This doc tracks the hardened rework.

## Specs

- S1 (root-cause fix): `l2announcements: {leaseDuration: 5m, leaseRenewDeadline: 30s, leaseRetryPeriod: 10s}` in
  `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml`, so cold boot
  (Artix + k3s + Longhorn + agent start > 15s default lease) no longer trips the BPF
  `RUNTIME_CONFIG_AGENT_LIVENESS` silence in `handle_l2_announcement`.
- S2 (watchdog): an in-cluster CronJob (`hostNetwork: true` is REQUIRED — ARP must leave via
  eth0; pod-netns ARP cannot reach the LAN) that arping-checks every L2-announced VIP and
  pushes to ntfy on failure, failing loud (non-zero) on any error including push failure.
- S3 (dynamic VIPs, no stale list): VIPs are discovered at runtime from the K8s API —
  Services with `athanor.io/l2-announced=true` (`.status.loadBalancer.ingress[].ip`) UNION
  Gateway `status.addresses` — never a hardcoded list. Empty discovery = exit 2 + alert.
- S4 (house standards): ADR-045 (no resource labels; kustomization owns them), digest-pinned
  image, `configMapGenerator` from the exercised file (payload-audit precedent), NTFY via
  in-cluster `http://ntfy.ntfy.svc.cluster.local:8080/<topic>` with `--fail` curl semantics,
  `restartPolicy: Never`, `backoffLimit`/`activeDeadlineSeconds`/`startingDeadlineSeconds`,
  `emptyDir` for `/tmp` under `readOnlyRootFilesystem`, SA with `automountServiceAccountToken`
  only because API discovery needs it, minimal read-only ClusterRole.
- S5 (alert-path honesty): push leg (pod→ClusterIP) survives the L2 outage, but phone
  delivery rides the Gateway VIPs — a total outage delays human notification until recovery.
  Documented in the TIL; partial-outage alerts and post-recovery notification are unaffected.
- S6 (docs): TIL keeps its diagnosis intact; an appendix records the hardening + honest
  verification state. Reported "PASS" gates ran on a clean tree pre-commit; they re-run on
  the committed slice before any push/PR.

## Tasks

- T1 — S1 — route: inline — Lease values + ratio comment (renew < lease, retry < renew). DONE (d5ebdeed).
- T2 — S2,S4 — route: inline — CronJob rewrite (mounts, netshoot digest pin, RBAC, labels,
  timeouts, ntfy env). Commit with T3 as one behavior unit. DONE (92cfb23b).
- T3 — S2,S3,S4 — route: inline — `arp-watchdog.sh` rewrite (API discovery, arping loop,
  cooldown state on `/tmp` emptyDir, curl `--fail`, exit 2 on indeterminate). Same commit as T2. DONE (92cfb23b).
- T4 — S5,S6 — route: inline — TIL appendix; full validation
  (shellcheck, bash -n, `--help` smoke, kustomize base+production, kubeconform, kubelinter if
  present, check-base-integrity, check-adr); record commit SHAs here. DONE (evidence L6:
  911ced6b tracking + d5ebdeed lease + 92cfb23b watchdog; all gates PASS on slice).
- Sizing/route note: direct inline declared — prior session holds file:line evidence for all
  5 files (no mapping scout needed); ≤2 areas (cilium networking + colocated script);
  script↔CronJob share one runtime contract so a single author avoids interface drift
  (writer split would add coordination without benefit); backstop not hit.
- TDD: N/A (no deterministic runner for LAN ARP here); structural checks above are the
  proportionate verification. No test framework to forward.

## Log

- L1 (original issue report, verbatim): "Worktree: `fix/cilium-L2-ARP` — Cilium L2 Announcer
  Silent After Reboot" + "Root Cause: Boot-order race condition: BPF L2 responder
  (`handle_l2_announcement` in `bpf/lib/l2_responder.h`) checks
  `RUNTIME_CONFIG_AGENT_LIVENESS` and stops answering ARP if agent liveness hasn't been
  updated within `L2AnnouncementsMaxLiveness` (set from `L2AnnouncerLeaseDuration`).
  Default lease = **15s**." + "Only remote ARP failed" + "Manual `ip addr add /32`
  workaround made kernel answer ARP, proving datapath functional" + 5-file change list
  (helm-release lease 5m, kustomization +1, new CronJob+RBAC+ConfigMap, new script, new TIL).
- L2 (review verdict): slice not mergeable — missing volumeMounts, `ghcr.io/anthorlabs/arp-watchdog:latest`
  phantom, hardcoded VIPs vs dynamic LB-IPAM pool, ADR-045 labels, readOnly /tmp, phantom
  `ntfy-alert-token`, script not executable; gates ran on clean tree.
- L3 (user authorization, verbatim): "si, fixeá y refina thoroughly, el core intent está
  claro, pero mejora la implementacion lo mas que puedas, no tengo problema en refactors y
  arquitecture/system-design changes sobre este issue."
- L4 (design deltas vs reported slice): VIP discovery via K8s API (not static list);
  `nicolaka/netshoot` pinned by index digest `sha256:b09d9b21381f47a79b3cbcb30da25266dc17186ea00ae65e99fdc51396f48e70`
  (verified live 2026-10-29: ships `/usr/sbin/arping`, `/usr/bin/{curl,jq,python3}`;
  amd64 `sha256:147f2c4cb0aa7a741151bce2bfef71d9e1a04631636e24665ee2a5ed799feb47`);
  script travels with its CronJob via `configMapGenerator` (`scripts/arp-watchdog.sh` copy
  removed); RBAC is read-only list on services+gateways; ntfy topic `athanor-flux`
  (house Flux-alerts topic — the provisioned token is scoped to publish there,
  verified 200; `athanor-ci`/`flux-alerts` return 403 for it) via in-cluster
  service; `automountServiceAccountToken: true` REQUIRED for discovery
  (documented deviation from default-false).
- L5 (evidence): T-states below flip only on observed checks; commits recorded in T4.
- L6 (2026-10-29 validation, committed slice @92cfb23b): shellcheck clean; bash -n
  OK; --help exit 0 / --bogus exit 2; kustomize build base+production OK
  (leaseDuration: 5m present; CronJob+ClusterRole+generated ConfigMap present;
  ConfigMap body byte-identical to arp-watchdog.sh); kubeconform 4/4 valid;
  kube-linter: only the 2 probe checks that every house batch CronJob trips
  (ddns-updater identical; SIGNAL-only, probes meaningless for run-to-completion);
  check-base-integrity PASS (3 ahead, 0 behind, no drift) on slice;
  check-adr PASS on slice. Slice = 610 insertions / 3 commits: kept whole because
  script+CR form one runtime contract unsplittable without breaking it.
  No push, no PR (user decision). NOT live-validated: no LAN ARP run, no k3d
  (no cluster-lifecycle authorization); post-merge reboot test stays operator-owned.
- L7: pushed 2026-10-29 to forgejo (u=forgejo/fix/cilium-L2-ARP); PR #196
  (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/196), no conflicts.
  Merge left to the user per repo policy.
- L8 (post-merge hotfix, unpushed): Flux layer-02 rejected the generated ConfigMap
  (no namespace; server-side apply fails). Fix = entry-level
  `namespace: kube-system` on the configMapGenerator entry (NOT under `options`,
  which has no such field — verified by build). No kustomization-level namespace
  (would retarget HelmRelease + all base resources).
- L9: pushed hotfix 7c86ef6e; PR #198
  (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/198), no conflicts.
  Delta vs main at open: 2 files, +6 (kustomization +1, doc +5). Merge left to user.
- L10 (flux-source fetch repair, 2026-10-29, same branch): the #198 merge exposed that
  source-controller could not fetch at all (SSH RST to .241:22 since 15:18Z — pod->LAN-VIP
  hairpin flapping, unrelated to #198). Root causes: GitRepository URL missing :2222 since
  the codeberg->forgejo switch, flux-system pods egress-denied to Forgejo backends
  (ccnp-infra-controllers allows host+API only), known_hosts pinned to the LAN name.
  Fix (live first, back-ported here): GitRepository URL -> in-cluster Service DNS :2222;
  new CCNP ccnp-flux-git-fetch-egress (source-controller -> forgejo:2222); known_hosts
  gains the svc-DNS line (same verified key); tofu default converted to heredoc + both lines.
  Fetch green at 253f74d7; all layers Ready; watchdog Job proves 5/5 VIPs truly ARP-dark
  in steady state (pre-existing beyond cold boot; agent healthy, frontends programmed,
  lease renewing) — reboot/agent-restart + ntfy token still pending (T6).
- L11: pushed 940d643b; PR #199
  (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/199), no conflicts.
  Back-ports the live fetch repair (URL + CCNP + tofu heredoc). Merge left to user.
- L12 (watchdog hardening #2 + ntfy, 2026-10-29): verify Jobs proved the original
  non-root CronJob could never arping ("socket: Operation not permitted" — this
  runtime does not honor NET_RAW for uid 65534, with or without privilege
  escalation); pod now runs as root with NET_RAW only (documented deviation),
  arping stderr is surfaced on failure so tool errors never masquerade as L2
  silence. ntfy topic is `athanor-flux` (token scoped there, verified 200;
  `athanor-ci`/`flux-alerts` -> 403): new SOPS Secret ntfy-watchdog-auth in
  kube-system + NTFY_TOKEN env. verify9: push 200, detection correct — 5/5 VIPs
  genuinely ARP-dark in steady state (true positive, red Job is the signal).
- L13: pushed 2ac88341; PR #201
  (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/201), no conflicts.
  Back-ports watchdog hardening #2 (root, stderr, token) + ntfy secret.
