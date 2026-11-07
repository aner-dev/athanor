# gateway-envoy-deep-fix — Root-cause the stall, unblock the forge, isolate the lab

Status: Planned — DO NOT IMPLEMENT in this session/worktree
(`fix/gateway-envoy-repair`, which owns only the incident + H1 knob).
Implementation happens in a fresh worktree + fresh session, in T-order.
Lane: live reads only until a per-operation human order; k3d/KVM per skill
`k3d-local-dev`; pre-merge live validation from here is a misroute.

Supersedes (as program, not as evidence): `odd/tasks/gateway-envoy-repair.md`
(Lane A diagnosis + H1 in PR #290, applied-unmerged). Evidence source, not
re-verified here: postmortem `docs/research/gateway-envoy-postmortem.md`,
`docs/research/hostlegacyrouting-roi.md` (perf FAQ + merge rule),
adversarial re-rationale 2026-11-04 (H1 plausible-but-ungated; A1
discriminator required; precedents weak; trigger unidentified).

## Objective

FIX a fondo the gateway-Envoy→pod upstream stall (S1 red since 11-02 14:09)
WHILE unblocking Forgejo UI/merges/CI-management in parallel (Lane B), so the
stall stops freezing the rest of the homelab — and build the isolation
capability (Lane C) so host-class debugging never again depends on the
human-relayed doas loop.

## Why

- S1 red blocks the human plane: `*.athanor.local` → 503, no UI, no PAT
  management, no merges, no CI visibility. Every other worktree is throttled.
- The stall survived 5 state resets + identical xDS + generic repro: the
  remaining hypotheses (BPF-vs-netfilter demux, BBR/socket, kernel 7.1) all
  live below xDS and need host-level evidence the current harness can't get
  without ~20 human batches (L10 lesson).
- Kata is NOT the isolation answer (see constraints); KVM lane gates are now
  partially closable (`/dev/kvm` proven present 2026-11-04).

## Specs

- S1: `curl -k https://forgejo.athanor.local/api/healthz` AND grafana health
  return 200 via gateway (not direct-pod). Same as repair-track S1.
- S2: A1 discriminator observed and recorded (frozen vs incrementing mangle
  counters during one failing curl) BEFORE any knob merge.
- S3: Unblock runbook works end-to-end: human reaches Forgejo UI, merges a PR
  via `gt`/API, reads CI status — all without the gateway.
- S4: No scope creep: kata stays deferred (`kata-containers-isolation.md`
  stands); VM lane stays design-only until its gates pass in order; CNP L3/L4
  scope of any service unchanged as a side effect.
- S5: Root cause stated as mechanism-at-a-hop (Q4 chain), not as correlation;
  "trigger sin identificar" remains an acceptable explicit result.

## Tasks

- [ ] T1 (S2+S5, read-only, human batch): A1 discriminator. During ONE
  controlled failing curl, delta `iptables -t mangle -L -v -n` +
  `-t raw -L -v -n` on the `-m socket --transparent → MARK --set-xmark 0x200`
  rule; plus same-curl `cilium-dbg monitor --type drop`, `hubble observe`
  verdict, `ss -tnp` owner, `bpf ct list` fresh-sport. Frozen → H1 supported;
  incrementing → H1 refuted as sole cause, pivot to H2/kernel. Route: inline
  (reads only), no worker.
- [ ] T2 (S1, gated on T1): knob decision. ONLY if T1=frozen: merge #290,
  Flux reconcile, immediate S1 + `envoy-repro` re-verify, revert ready
  (symmetric 30–90s flap). If T1=incrementing: revert H1 line, test H2 (BBR
  scope: `bbrHostNamespaceOnly:true` or disable) as the narrower knob first.
  Base-integrity vs `forgejo/main` before push (branch was 14 behind at L30).
  Route: inline (one-line + verify), human owns merge + reconcile order.
- [ ] T3 (S5, read-only forensics + proposal): kernel track. Human: `pacman.log`
  around 11-01/02, `journalctl --list-boots` + `uname -r` per boot,
  `IgnorePkg` state. Assess retest-to-latest: hold-lift condition from
  `fix-cilium-probe.md` (Cilium ≥1.20.2) is NOW satisfied at live 1.20.4 — but
  two prior latest-kernel rollbacks + one linux-lts rollback (user memory, now
  Engram obs 1400) forbid direct-on-host retest: proposal must route through
  the Lane-C KVM guest first. Route: inline reads, delegated proposal review.
- [ ] T4 (S3, Lane B unblock runbook, docs + minimal manifests only):
  codify the gateway-independent management path: (a) `kubectl port-forward
  svc:3000 → 127.0.0.1:18080` UI access (L23 precedent, keyring login kept);
  (b) `gt` PR create/merge via API + port-forward (L23 workaround for the
  `read:organization` scope gap); (c) runner already green via ClusterIP R1 —
  document, don't touch; (d) registry `:9443` pull/push path (known-good per
  obs 894) for CI images while `:443` scans stay realm-blocked; (e) TCP-bypass
  route pattern (`:9444`/NTFY-1 template) as documented fallback, never
  duplicated blindly. Validate: kustomize + kubeconform scoped, no live apply
  without order. Route: single bounded writer (multi-file docs, disjoint from
  Lane A surfaces) or inline if small at pickup.
- [ ] T5 (S4, Lane C isolation, design-only): adopt `datapath-debug-harness.md`
  T2/T3 with fresh evidence. CLOSED 2026-11-04: T3-gate-1 (`/dev/kvm` present:
  `crw-rw-rw-`, `kvm_amd` loaded, `svm` flag). OPEN: gate-2 capacity
  (run `capacity-analyst` procedure: 12c/27Gi, ~9Gi avail at sampling — 4c/8G
  guest plausible, must be proven, NOT assumed; qemu NOT installed — only
  podman + docker stub); gate-3 recurring need (CONFIRMED: two datapath
  incidents in a week). Design must cover: guest kernel = 7.1.9 family first,
  then latest-kernel guest for the T3 retest; fixture portability from k3d;
  merge-back contract (ONLY GitOps config merges; live state never merges).
  Kata explicitly OUT: wrong tool for host repro (guest kernel ≠ host kernel,
  no host BPF maps/TCX to debug) AND upstream-closed for our Podman engine
  (`kata-containers-isolation.md` §§3–4, verdict deferred stands). Cheaper
  win first: ephemeral privileged debug pod (T2) — agent root-equivalent via
  `kubectl exec`, k8s-audited, kills the doas/tty problem TODAY without a VM.
  Route: design doc delegated, build only on second authorization.
  Isolation doctrine SSOT from 2026-11-04: `docs/guides/virtualization-security.md`
  (A–D answered: FOSS parity on Linux yes, sbx edge is wrapper not boundary;
  resource math + UMA ~3 GiB net reclaim; microVMs real trend + commercial push;
  KVM standardized with hardening checklist).
- [ ] T6 (close): upstream #49784 follow-up with T1 verdict + whatever T2
  decided; delete `envoy-repro` namespace on order; retire note; fresh-session
  review before any merge (repo rule).

## Constraints

- Live node: reads freely; writes (flushes, restarts, applies, reboots,
  kernel ops) ONLY on explicit per-operation human order. Secrets: names only.
- Single-writer live; coordinate with any L4-window holder before touching
  Cilium/Gateway infra.
- `forgejo` canonical remote; base integrity + ADR check before push.
- New worktree (if needed) created by the HUMAN via `wt`
  (`wt switch -c <type>/<slug> --base forgejo/main`); agent never branches in
  the principal checkout, never runs `wt merge`/`wt remove`.
- T5 builds nothing in this track. Kata adoption is NOT authorized here.
- No commits/push/PRs by workers; merge + reconcile are human decisions.

## Log

L1: User 2026-11-04 (asks 1–4): (1) kernel latest tried twice + linux-lts,
both rolled back — documented anywhere or head-only? maybe retest latest.
(2) "creemos un .md curado para el analisis del ROI y trade-offs de
hostLegacyRouting:true y sus posibles causas" + DeepSeek paste (legacy-stack
perf degradation indistinguishable on single-node?). (3) "https://forgejo.athanor.local
(y *.athanor.local supongo..) no funciona, me da: upstream connect error...
connection timeout. No puedo ver CI en verde, entrar a UI, PAT management,
merge, etc. entonces, podemos crear un ODD para fixear a FONDO este gateway
envoy issue mientras al mismo tiempo desbloqueamos forgejo UI y demas merges
y CI de otros worktrees en paralelo? ... debemos racionalizar una KVM
isolation/kata containers o algo asi? ... racionalizemos esa implementacion."
(4) "hasta ahora entiendo que NO sabemos la root cause. El paquete es
dropeado en algun salto entre el 'pod->envoy' communication, pero muchos hops
pequeños pasan y no sabemos en cual exactamente; es esto correcto? O podes
darme mas clarificacion con respecto a la 'mecanicidad' del issue?"
L2: Plan authored 2026-11-04 in `fix/gateway-envoy-repair` session. Evidence
closure this turn: kernel saga IS documented (Engram 231/234 +
`fix-cilium-probe.md`); double-try + linux-lts was head-only → saved as Engram
obs 1400; `/dev/kvm` proven present (was T3-gate-1 open item); ROI doc at
`docs/research/hostlegacyrouting-roi.md` (DeepSeek: right on perf, misses BBR,
not a merge justification). Pickup: fresh worktree + fresh session, T1→T6.
L3: User 2026-11-04 follow-up (kata+podman? docker microVMs? mechanism
check? VM-build status? separate-host ideal?). Verdicts recorded: kata+podman
still NO upstream (Limitations.md verbatim, #722 open, #17070 not planned) —
needs Docker ≥22.06 OR containerd+nerdctl (CNCF, no Docker-Inc account);
moby engine is Apache-2.0, the corporate part is Desktop/SaaS/sbx-login.
Docker Sandboxes (sbx, 2026, own closed VMM, account-tied) is the WRONG tool
for host-datapath repro (guest kernel ≠ 7.1.9 host, no host BPF maps/TCX) —
same disqualifier as kata; plain QEMU/KVM stays the repro answer (open,
/dev/kvm ready, qemu NOT installed). Mechanism: upstream socket is
CONNECTING (SYN-SENT), not listening — listener is the healthy downstream
side; loss is reply-demux stack→socket (mark/routing/socket-match), consistent
with A1 discriminator. VM build: NOT in this session (S4 + T5 gates); debug
pod (T2) is the today-win, KVM guest the gated second step. Unblock-first
sequencing adopted: T4 runbook before/in-parallel-with T1 so other worktrees
resume even with S1 red.
