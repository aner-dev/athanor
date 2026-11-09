# datapath-debug-harness — Agent host-level debug capability + triage doctrine

Branch `feat/datapath-debug-harness` from `forgejo/main` (`e8061e26`). Plan-only commit; per-task lanes at execution.

Status: Active. Date: 2026-11-02 (user-authorized plan; implementation starts in a fresh session — never in the authoring session/worktree `fix/gateway-envoy-repair`).
Lane: none (plan-only commit; per-task lanes declared at execution: T1 docs → L2-L3 local).

## Objective

Give agents a fast, safe path to diagnose host-level Cilium/datapath faults
(like the 2026-11-02 gateway-Envoy→pod upstream stall) without the
human-relayed `doas` batch loop, and preserve the incident's lessons as
harness doctrine (skills, TILs, confirmed design decisions).

## Why

The incident diagnosis took ~20 human-executed batches because: the agent
shell has no tty (doas always prompts, background doas impossible), the
Cilium image lacks net-debug tools, ptcpdump-on-TC is blind to pod→host,
and no triage runbook existed. Each finding was re-derived from scratch.
A VM repro lane was also requested to test host-class fixes with full root
before merging only GitOps config back.

## Specs

- **S1**: "con todo este 'contexto curado' que creaste, tenes informacion suficiente para una mejora del harness y/o documentacion util para cambios arquitectonicos y de diseño del cluster? bpftool usage, agentic skills, cilium knowledge, constraints & disadvantages of the current setup."
- **S2**: "Y lo mismo para lo positivo; reenforcement de current design patterns & standards, confirmacion de decisiones tomadas anteriormente, refinings y/o extensiones de current structure."
- **S3**: "el 'doas manual dev command workflow' que pasamos fue cumbersome y MUY CONTRAPRODIVO; existe una manera de crear un entorno isolated donde el agente pueda fixear y tirar 'doas' commands sin requerir mi permiso? Requeriría quiza alguna logica VM? qemu, kata containers, etc, para 'simular' un entorno 'HOST' y despues de testear la config en ese host isolated 'mergear' la host config fixed?"
- **S4**: "nada de implementar, estamos planeando y racionalizando la creacion e implementacion de esos features. Asi que primero analiza todos thoroughly, luego del deep-analysis dame las recomendaciones finales. Quiza se puede encapsular todo en un ODD plan para implementarlo en otro worktree; en ESTE y en ESTA Session NO sera ejecutado."

## Tasks

- [x] T1 (S1+S2, docs-only, zero risk): triage doctrine batch. (a) New skill `gateway-upstream-triage`: exact command chain EDS → per-curl counter delta → fresh-sport CT watch → filtered `cilium-dbg monitor` (with head-truncation warning) → `ss -tnp` owner check → `iptables-save -c` counters → `ip route get ... iif` (never bare `from`) → `bpftool net/map` generations check; include "healthy baselines" section to be filled post-S1-green (or in k3d). (b) TIL batch: ptcpdump-TC ingress blindness; doas no-persist + tty-tickets (background doas impossible); `ip route get from` without `iif` lies; bpftool 15-char name truncation; detached BPF generations are inert until proven consulted; ProxyRedirect CT flag on TPROXY flows; NOTRACK→zero kernel SYN_SENT is normal; kubelet shares cilium_host src IP (CT diff pollution); Envoy metrics `:` vs `_` naming. (c) shell-paste-harness additions: bg-doas SIGTTOU/SIGTTIN rule + no-`head -N` wrap rule. (d) skill-registry update after skill changes (per gentle-ai-skill-registry). Route: direct inline (docs only), small commits per doc. Validate: repo docs checks only.
- [x] T2 (S3, needs ADR first): autonomous debug capability. (a) Scoped read-only doas wrapper (root-owned script, fixed subcommands only: bpftool show/dump, ss, iptables-save, tc, ip, conntrack -L, ptcpdump; NO arg interpolation) + `permit nopass` for exactly that path. Kills ~90% of roundtrips; writes stay human-gated. (b) Ephemeral privileged debug pod manifest (hostNetwork+hostPID+privileged, runAs root 0, net-debug tooling: curl/wget/tcpdump/bpftool/iptables/conntrack, bpffs hostPath) + usage/disposal runbook: create on demand, agent drives via kubectl exec (no tty-ticket problem, k8s-audited), DELETE on close. HONESTY NOTE for the ADR: this is root-equivalent access through k8s RBAC — it relocates trust + audit, it does not reduce it. Disruptive writes from it keep the explicit per-operation order rule. Route: delegated (multi-file + new manifests), ADR-0XX first (contradicts the standing "agent never runs sudo" doctrine in k3d-local-dev).
- [x] T3 (S3, design-only, triple-gated): KVM repro lane design (no building). Gates, in order: (1) KVM present on node (`ls /dev/kvm` — human check, still open); (2) capacity check passes per capacity-analyst procedure (node has 12c/28Gi, ~11%/50% used at sampling — a 4c/8G VM plausibly fits, must be proven against hardware-limits.md, NOT assumed); (3) recurring need confirmed (two datapath incidents in a week: L7 outage + this one — case exists). Design must cover: base image choice (same kernel 7.1.9 family), fixture portability from the k3d harness, and the merge-back contract — ONLY GitOps config merges back (Helm values, CNPs); live state (pins, conntrack, processes) never merges, it becomes triage runbooks. Explicit non-design: kata containers (wrong tool — isolates workloads, does not replicate the host). Route: delegated design doc first, build only on second authorization. Also audit: which node config (sysctl/modules/persistent iptables) is hand-managed vs GitOps — if unmanaged, that gap gets its own decision (manage it or accept drift explicitly).
- [x] T4 (close): upstream #49784 follow-up posted (owned by the incident track T5; listed here only as dependency note), retire note for the debug pod lane, fresh-session review of any manifest before merge per repo rule.

## Constraints

- No implementation in the authoring session/worktree. Ever. (S4)
- No secrets in docs or code; SOPS/teller untouched.
- Scoped doas MUST NOT be blanket NOPASS and MUST NOT cover writes; the wrapper allowlist is the audit boundary.
- The debug pod is ephemeral by contract; a standing privileged pod is a different proposal and is NOT authorized here.
- VM lane stays design-only until all three gates pass in order.

## Log

- L1: User 2026-11-02 (verbatim S1+S2): "con todo este "contexto curado" que creaste, tenes informacion suficiente para una mejora del harness y/o documentacion util para cambios arquitectonicos y de diseño del cluster? bpftool usage, agentic skills, cilium knowledge, constraints & disadvantages of the current setup. Y lo mismo para lo positivo; reenforcement de current design patterns & standards, confirmacion de decisiones tomadas anteriormente, refinings y/o extensiones de current structure. el 'doas manual dev command workflow' que pasamos fue cumbersome y MUY CONTRAPRODIVO; asi que, existe una manera de crear un entorno isolated donde el agente pueda fixear y tirar 'doas' commands sin requerir mi permiso? Requeriría quiza alguna logica VM? qemu, kata containers, etc, para "simular" un entorno "HOST" y despues de testear la config en ese host isolated "mergear" la host config fixed?"
- L2: User 2026-11-02 (verbatim S4): "nada de implementar, estamos planeando y racionalizando la creacion e implementacion de esos features. Asi que primero analiza todos thoroughly, luego del deep-analysis dame las recomendaciones finales. Quiza se puede encapsular todo en un ODD plan para implementarlo en otro worktree; en ESTE y en ESTA Session NO sera ejecutado."
- L3: Plan authored in `fix/gateway-envoy-repair` session (incident context owner). Pickup: branch `fix/gateway-envoy-repair` @ `dc4a4c2a`+ (this file), or `forgejo/main` after that branch merges. Implement in a fresh worktree + fresh session, T1→T4 in order. T4's upstream item belongs to the incident track; this plan only notes it.
- L5: T2 (S3, needs ADR first) done 2026-11-05 — handoff/odd/datapath-debug-harness/handoff/t2-debug-capability: ADR-112 Proposed (scoped read-only doas wrapper + ephemeral debug pod, honesty note + k3d-local-dev scoping, no 110 collision with main); wrapper scripts/cilium-debug-wrapper.sh (allowlist, deny-by-default) + doas.d snippet (permit nopass exact path only); debug pod reference yaml + runbook docs/guides/debug-pod-ephemeral-* (Flux-excluded by location, DELETE-on-close); validation bash -n OK, yq + kubeconform strict Valid:1, shellcheck clean, vocabulary clean, check-adr 7/7 incl. base collision. No secrets, no live apply, docs/scripts scope only. 2026-11-09: renumbered 111→112 on PR #312 merge (main took 111 for host-credential-provisioning).
- L6: 2026-11-06 — T3 gates 1-3 GREEN: (1) KVM present (`ls /dev/kvm` → device exists; `cat` EINVAL expected for a device node); (2) capacity PASS (4c/8G VM vs headroom 6900m/26Gi, snapshot in sync, host-level caveat recorded); (3) recurring need CONFIRMED (3 episodes: 11-02 L7 outage, 11-04 proxy-return, 11-06 relapse). Runner green (human: no stuck jobs + Nov-6 runs picked-up/executed 17:27→17:57). CT snapshot (human batch, no controlled curl in flight): residual ProxyRedirect entries toward 10.42.187.74:8080 (Tx 0x00/Packets=0/RxClosing, ~30s old) + unanswered pod→VIP:443 SYNs — INCONCLUSIVE without fresh-sport probe per the skill's own rule, left as follow-up; gateway→forgejo/grafana path independently verified 200/302, so this is NOT the gateway stall.
- L7: 2026-11-06 — T3 design done (handoff/odd/datapath-debug-harness/handoff/t3-kvm-design: docs/research/kvm-repro-lane-design.md, 84 lines, gates cited, kata excluded, 3 unmanaged items with decisions; 46a83fb6; vocabulary clean). RETIRE NOTE (debug-pod lane, T4): the lane was incident tooling for the 11-02/11-04 gateway stalls; with L7 green (gateway 200/302 verified) the lane retires to reference-only — ephemeral contract stands, no standing pod authorized, reactivation needs a new incident + new authorization. Upstream #49784 follow-up: owned by incident track (their L21; worktree merged/retired, not re-verified from here). Manifest review: parent spot-check + validators (bash -n, kubeconform strict, shellcheck, vocabulary, check-adr 7/7); no merge pending so no fresh-session gate fires. T1 baselines: gateway 200s recorded, runner/CT pending per L6.
- L4: T1 (S1+S2, docs-only) done 2026-11-04 — handoff/odd/datapath-debug-harness/handoff/t1-docs: skill gateway-upstream-triage (c6c926cd), 9 TILs 2026-11-02-*.md (47a5aaa3..1fcb5e4d), til README index (a6c82df7), shell-paste rules 6-7 (1079a050); registry .atl refreshed + Engram skill-registry id 5. Healthy baselines stay EMPTY pending S1-green. T2/T3 untouched, no live access, no merge, docs/skills scope only.
