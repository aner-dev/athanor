# Edge LB plaintext (migrate NodePort → LoadBalancer .244) + LB-over-NodePort standard

Authorized slice: replace the incident NodePort probe (`headscale-plaintext`
:30443, live-only) with a git-owned LoadBalancer Service on VIP `.244`
carrying plaintext HTTP to headscale:8080 for TS2021 Noise enrollment, plus
standardize LB-over-NodePort (convention + ADR-102). Zero change to
`server_url` (per-client login-server override already proven).

## Specs

- S1: "Analiza si podemos usar LB en vez de NodePort, NodePort siempre es
  referenciado como una mala, innecesaria y riesgosa practica."
- S2: "si, ejecutá. Pero tambien crea la docs/conventions y una ADR para
  estandarizar esto, SIEMPRE LB OVER NODEPORT. y el porqué y rationale,
  trade-offs, etc."
- S3: LB TCP-forward must carry Noise upgrade exactly like the NodePort did
  (raw TCP, no Envoy): verify by workstation re-enrollment via
  `http://192.168.100.244`, then phone re-enrollment ceremony.
- S4: No push/PR/merge without explicit operator order (standing repo rule).

## Tasks

- [x] T1 manifest: `apps/headscale/base/service-plaintext.yaml` (LB .244,
  label `athanor.io/l2-announced=true` for pool IPAM + future L2),
  registered in base kustomization; validate via kustomize build (S1/S2)
  → `ca8ce790`
- [x] T2 apply + manual `/32` (L2 silent, same as #14) + verify Noise via LB
  (workstation `tailscale up --login-server=http://192.168.100.244`) (S3)
  → `ca8ce790` (rc=0, both nodes in netmap)
- [x] T3 phone ceremony on LB URL (fresh single-use key, user types/taps) (S3)
  → new node `honor-x6a-plus-1` .3, pong 10ms, stale .2 deleted
- [x] T4 delete live NodePort svc; revert useless `RequestHeaderModifier`
  filter in `route-external.yaml` (proven ineffective) (S2)
  → `ca8ce790` (`allocateLoadBalancerNodePorts: false` + nodePort patched
  out; filter was live-only, wiped via render re-apply)
- [x] T5 convention `docs/conventions/lb-over-nodeport.md` + ADR-103 with
  rationale + trade-offs (S2) → `8ca36ced` (check-adr 7/7 PASS)
- [x] T6 work-unit commit(s) on fix branch, no push (S4)
  → `ca8ce790`, `8ca36ced`, `597ab4ee` on `feat/headscale-access`

## Log

- L1 (verbatim original): "NodePort dijiste? pero no prefermios siempre
  LoadBalancer Service en el cluster? creo que es incluso una conmvention.
  Analiza si podemos usar LB en vez de NodePort, NodePort siempre es
  referenciado como una mala, innecesaria y riesgosa practica." + "si,
  ejecutá. Pero tambien crea la docs/conventions y una ADR para estandarizar
  esto, SIEMPRE LB OVER NODEPORT. y el porqué y rationale, trade-offs, etc."
- L2: no written LB-over-NodePort convention exists (grep docs/conventions:
  zero matches) — de-facto 100% LB on external Services; ADR fills the gap.
- L3: pool `athanor-lan-lb-pool` `.240-.254`, 11 free; `.244` verified free
  (INCOMPLETE + 100% loss); pool selector = `athanor.io/l2-announced=true`.
- L4: pod exposes no `:3478`/udp → LB swap does NOT fix STUN; relay still
  needs the upgrade fix (Workstream B). Migration is hygiene, recorded.
- L5: slice complete 2026-10-29 ~10:37 -0300. 3 work-unit commits on
  `feat/headscale-access` (NOT pushed): `ca8ce790` (edge LB + CNP),
  `8ca36ced` (standard + ADR-103), `597ab4ee` (incident docs + mirror).
  NOTE branch mismatch: this worktree sits on feat/headscale-access;
  PR #193's fix/* commits are not in this history — push destination
  needs explicit order (ask-on-risk; branch is 1126 commits/181k lines
  vs origin/main, needs a chain strategy at delivery).
