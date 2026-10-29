# ODD — Networking Guide: Cilium + Gateway API (PLAN ONLY)

Two-line header: assemble the scattered networking standards (ADRs, guides,
manifests) into one comprehensive networking document that answers every
user question honestly — with each claim marked VERIFIED / PARTIAL /
UNVERIFIED against evidence, never rubber-stamped — plus the owed skill gap
and D2 diagrams. Tailscale stays PENDING (headscale ODD in flight; one-line
DERP boundary only). Execution lives in a `feat/networking-guide` worktree
(human-born via `wt`); this document travels there as its first commit.
PLAN ONLY: no push/PR/merge without operator order.

## Specs

- **S1**: Foundation (assemble): why Cilium + Gateway API from repo evidence
  (ADR-056 consolidation → 026 placement + 050 LB-IPAM/L2 exposure; ADR-022
  history → 061 dual selector standard + 081 gates + 086 tiers); deployed
  reality as observed (Gateway Envoy yes, no per-app CECs, L3/L4 identity
  policy, Hubble visibility redacted, `authentication.enabled:false`,
  `encryption.enabled:false` single-node); Gateway placement/exposure
  (026/050/083), CCNP catalog tour, DNS plane (Blocky/LB pool/L2),
  Cloudflare Tunnel interplay (edge TLS, origin certs, tunnel-identity fix).
- **S2**: Honest comparison appendix (CREATE, the load-bearing piece): mark
  each user claim — (a) "cilium mTLS better than istio/linkerd":
  UNVERIFIED, no evaluation recorded, only a non-normative table in
  `cilium-service-mesh-extension.md`; app-mTLS explicitly banned per
  ADR-019; (b) "cilium 15x more powerful than flannel/calico": FICTION —
  no bake-off exists anywhere (Calico: zero hits), do NOT invent one;
  record the real architectural difference (eBPF datapath, identity policy,
  same-datapath Gateway) without multipliers; (c) resource-ROI: PARTIAL —
  single shared Envoy vs per-pod sidecars is real architecture, but no
  measurement exists; state the gap, don't fill it with numbers.
- **S3**: Mesh-future note (assemble + CREATE the missing analysis plan):
  TRIED (SPIRE) → FAILED (probe SIGKILL 137, single-node no-HA-benefit) →
  DEFERRED with re-entry criteria per ADR-061 (multi-node / beyond-LAN /
  compliance; cheaper first: WireGuard/IPsec). Missing and owed: WireGuard
  cost measurement on single node, SPIRE re-enable patch design, multi-node
  trigger definition, L7 policy pilot candidate, WireGuard/BGP state (why
  off + re-entry).
- **S4**: Default-deny & zero-trust (assemble): rationale (least-privilege,
  lateral containment); HOW (global CCNP baseline + A/B/C layering, 061
  lanes + 081 gates + 086 tiers, fail-closed discipline); tradeoffs &
  constraints as observed (silent-match-nothing, Tier-2 blast radius,
  Envoy source-identity T11 proof, dead selectors, `enableDefaultDeny`
  migration deferred); authoring workflow (081 gates) + failure case studies
  (T11, ntfy alert-path); Hubble/smoke as policy signal
  (`tests/network/zero-trust-smoke.sh`).
- **S5**: Skills (CREATE): `design-cilium-policy` is a DANGLING reference —
  `workload-decision-review` routes CNP questions to a skill file that does
  NOT exist; author it (081 Gates A-C + 061 lane table + 086 tiers +
  contract checklist); propose/refine decision on the owed
  `external-app-exposure` skill. No upstream cilium skills expected; ours
  are bespoke by design.
- **S6**: Visuals + guards: up to 5 D2 diagrams (sources in `docs/diagrams/`
  + rendered SVG, both committed): L2→LB→Envoy→HTTPRoute→backend flow;
  A/B/C layering; short/long/both selector tree; baseline-deny verdict
  path; tunnel-identity fix sequence. TDD off (docs/diagrams/yaml — verify
  by effect: CI, smoke, `d2` render, link checks); publishability per the
  secret-management redaction page (deny-list: IPs/CIDRs, versions,
  topology-leaking labels); base `forgejo/main` +
  `check-base-integrity.sh --base forgejo/main --all`; ask-on-risk.
- **S7**: Route: delegated direct. Assembly + appendix + mesh note + skill +
  diagrams = separable units; scouts return file:line evidence; workers read
  this doc through `## Log`.

## Tasks

- [x] **T0** — Reconcile: fresh session, `mem_context` + `mem_search` +
  read this doc through Log; inventory + verdicts still true on
  `forgejo/main` @ `253f74d7`; `check-base-integrity.sh --base
  forgejo/main --all` PASS (ancestry + tree-drift, head 1 ahead / 0
  behind). Target file: expand `docs/guides/homelab-networking.md`
  (28-line stub) into the comprehensive guide — no new filename.
  T0 commit: `3bed0c9c`.
- [x] **T1** — Assembly (S1+S4): foundation + zero-trust HOW, linked.
  Scout `mvtvciw5-1-d1b0` (G1-G8) + 2 inline spot-checks; guide written
  inline (single file, no writer trigger). Deny self-scan clean
  (one `/29` historical literal removed). T1 commit: `91afc57e`.
- [x] **T2** — Honest appendix (S2+S3): Appendix A (mTLS UNVERIFIED /
  15x FICTION / ROI PARTIAL, closure criteria, no invented numbers) +
  Appendix B (SPIRE tried→137→deferred, off-state, 5 owed gaps). BGP
  absence verified by grep. Deny self-scan clean. T2 commit: `18dc7426`.
- [x] **T3** — Skill (S5): authored `design-cilium-policy`
  (081 Gates A/B/C + 061 lanes + 086 tiers + contract checklist +
  exemplar pointers); `external-app-exposure` DECIDED = no new skill
  (`website-exposure.md` owns it); 4 sibling dangling skills recorded
  as out-of-scope follow-up. Single new file, inline (no writer
  trigger). T3 commit: `033fe7ab`.
- [x] **T4** — Diagrams (S6): 5 `.d2` + SVG pairs
  (`docs/diagrams/`), all `d2 v0.9.0` render-verified, deny self-scan
  clean; `mise.toml` pin + `mise.lock` update included in slice.
  T4 commit: `39a72845`.
- [x] **T5** — Close: checks below (L3); pointer fix (5 ellipsis →
  full paths, 41/41 resolve); README descriptions updated for the
  rewritten guide; T5 commit: PENDING (SHA recorded post-commit).

## Log

- **L2 (T0 reconcile, 2026-10-29, base `forgejo/main` @ `253f74d7`)**:
  base-integrity PASS; ADRs 022/026/050/056/061/081/086 present;
  `encryption.enabled:false` + `authentication.enabled:false` + SPIRE
  SIGKILL-137 note verified in `cilium/base/helm-release.yaml:486-510`;
  ADR-019 app-mTLS ban holds; Hubble redact block present (`:286-303`);
  CCNP catalog = 8 files; `tests/network/zero-trust-smoke.sh` matrix
  present (12 asserts); mesh-extension comparison table non-normative
  (UNVERIFIED holds); Calico: sole repo hit is this doc (FICTION holds);
  `design-cilium-policy` dangling confirmed (routed 4x in
  `workload-decision-review/SKILL.md`, file absent);
  `external-app-exposure`: zero hits (owed decision confirmed);
  `docs/diagrams/` absent (T4 creates); `d2` NOT in `mise.toml`
  (T4 must pin, secret-track precedent: `aqua:d2lang/d2 0.9.0`);
  publishability deny-list = `docs/portfolio/content-spec.md` §2.1
  (5 categories: IPs/CIDRs, hostnames/topology, versions, account IDs,
  secret paths) — S6 guard for guide + diagrams.

- **L3 (T5 close, 2026-10-29)** — checks: `check-base-integrity.sh
  --base forgejo/main --all` PASS (6 ahead / 3 behind `d8b9e133`, no
  file overlap); guide+skill pointer audit 41/41 resolve with valid
  line ranges (blocky CNP path corrected to
  `controllers/extended/...`); `d2 v0.9.0` 5/5 renders observed;
  deny self-scans clean (guide, skill, diagrams); mise pin installed
  (`v0.9.0`, lock updated); skill needs no registry (catalog is
  external-sources only); kustomize L2 N/A (no manifests touched);
  live smoke NOT run (needs kubeconfig; never blind in CI) —
  PROVISIONAL items stay marked in-guide. Commits: T0 `3bed0c9c`,
  T1 `91afc57e`, T2 `18dc7426`, T3 `033fe7ab`, T4 `39a72845`.
  Slice: 15 files, +1083/-40 (~1123 authored) → exceeds the ~400-line
  delivery budget: chain strategy (`stacked-to-main` vs
  `feature-branch-chain`) is the open decision for the review session.
  External stale pointer (follow-up, other track):
  `odd/tasks/headscale-deployment.md:10` cites the removed
  `(subnets, LB pool ...)` stub content. `Risk: item 3` (guide rewrite
  touched README-linked content) — mitigated inline (README
  descriptions updated this slice), headscale pointer flagged, no
  manifest/contract changes anywhere.
  Next: review session in FRESH context before PR (doc + SHAs above
  are the handoff); no push/PR/merge without operator order. cilium+gateway
  API es la core foundation, es adonde va el k8s networking moderno, y por
  eso la elegí. Ademas de ser la mas 'poderosa' y con mas potencial en
  terminos de funcionalidad y management. El enfoque es aprender lo que es
  fundamental y mas usado a presente y a futuro, thus cilium+gateway API. 2:
  istio & linkerd estan descartados como mTLS por over-engineering y porque
  cilium mTLS es mejor (confirmá esto). 2.1: cilium service mesh mTLS esta
  pending su analisis; lo intente en el pasado y parecía un gasto de
  resoruces inecesario/ahorrable y algo complejo de integrar; errores en
  config & upstream unstability due to 'beta' feature. 3: porque cilium y NO
  flannel o calico? basicamente, cilium es 15 veces mas poderoso, modern
  networking, y demandaba y demandó (lo estudie mucho tiepo, y duramente)
  una curva de aprendizaje mas empinada, que dió y dá su ROI y valor. Ademas
  creo que es incluso mas ROI en temrinos de resources, aunque eso hay que
  verlo. 4: default-deny & zero-trust posture. Rationale de porqué;
  implementacion (el COMO); trade-offs y constraints. 5: tailscale. <- este
  dejalo pending, heasdcale esta en camino/ejecucion, luego haremos el
  explore y el 'filling' de su doc area. 6: agentic skills. Al parecer, no
  hay cilium agentic skills upstream by cilium project. Explicar las mias
  propias, analizar si crear mas y/o refinar la actual. Harness. 7: que
  mas? todas esas preguntas debe responderlas la documentacion
  satisfactoriamente"
