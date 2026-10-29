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

- [ ] T1 manifest: `apps/headscale/base/service-plaintext.yaml` (LB .244,
  label `athanor.io/l2-announced=true` for pool IPAM + future L2),
  registered in base kustomization; validate via kustomize build (S1/S2)
- [ ] T2 apply + manual `/32` (L2 silent, same as #14) + verify Noise via LB
  (workstation `tailscale up --login-server=http://192.168.100.244`) (S3)
- [ ] T3 phone ceremony on LB URL (fresh single-use key, user types/taps) (S3)
- [ ] T4 delete live NodePort svc; revert useless `RequestHeaderModifier`
  filter in `route-external.yaml` (proven ineffective) (S2)
- [ ] T5 convention `docs/conventions/lb-over-nodeport.md` + ADR-103 with
  rationale + trade-offs (S2)
- [ ] T6 work-unit commit(s) on fix branch, no push (S4)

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
