# vpn.athanor.fyi road access — tracker (PLANNING, no implementation authorized)

Status: planning. This doc records scope, evidence, and the decision
boundary. Implementation lives in a gateway-domain lane, NOT here.

## Objective

Make `https://vpn.athanor.fyi` serve the tailnet control plane from
off-LAN (road enroll + road exit), ending the LAN-only era (VIP/port-forward
bypass) of `feat/headscale-setup`.

## Current state (verified 2026-11-02)

- **Public DNS: LIVE.** DoH (`cloudflare-dns.com`) returns A
  `172.67.146.79` + `104.21.79.148` (Cloudflare edge, TTL 300). The tofu
  `cloudflare_dns_record.vpn` (CNAME → `<tunnel>.cfargotunnel.com`,
  proxied) IS applied — the Oct-30 NXDOMAIN gap is closed.
- **Tunnel lane (code):** `apps/portfolio-site/base/cloudflared-config.yaml`
  routes `vpn.athanor.fyi` → `https://cilium-gateway-external-gateway:443`
  with `originServerName: vpn.athanor.fyi`. The tunnel does NOT bypass
  Envoy — it dials into the same external-gateway HCM.
- **LAN split-horizon (code+live):** Blocky maps `vpn.athanor.fyi` →
  `192.168.100.240` (external-gateway VIP). On LAN, `.fyi` == Envoy
  direct; off LAN, `.fyi` == CF edge → tunnel → Envoy. Both paths
  converge on the same HCM.
- **The remaining defect (single):** Envoy HCM `upgradeConfigs:
  [{upgradeType: websocket}]` only (verified live on both listeners,
  Cilium 1.20.3 / envoy 1.38.6). TS2021 (`POST /machine/register`,
  ALPN-less TLS + `Upgrade: tailscale-control-protocol`) dies 403
  pre-proxy, zero backend contact (proven 2026-10-30, L8/L9 of
  `odd/tasks/headscale-setup.md`). This is NOT the H1/H2/H3 defect of
  `fix/cilium-gateway-upstream` (post-reboot total 503, SYN-ACK loss) —
  different mechanism, same Gateway.
- **Android trust: OK by construction.** CF edge presents a public-root
  cert (tailscale#8085 satisfied); no private CA involved on this path.

## Decision to make (gateway-lane owner)

- **Option A (L7):** find/support a knob for additional `upgradeTypes`
  (Cilium Gateway API has none today; upstream issue drafted but NOT
  filed — see `odd/tasks/upstream-cilium-upgrade-knob-DRAFT.md`, AI-policy
  + non-mandatory rationale recorded in Engram).
- **Option B (L4, F2 precedent):** TLS-passthrough TCPRoute for
  `vpn.athanor.fyi` SNI straight to the headscale pod. Opaque TCP+TLS has
  no Upgrade concept — dodges the HCM entirely, zero upstream needed.
  Requires headscale serving TLS with a publicly-trusted cert (or
  re-encrypt with one).

## Out of scope here

Backend, policy, keys, enroll ceremony (`feat/headscale-setup` owns
those). DERP exposure (sequenced after this; own task). Node-3 cleanup,
phone/laptop enrolls (headscale-setup T3).

## Acceptance

1. From mobile data (WiFi OFF): `tailscale up
   --login-server=https://vpn.athanor.fyi` with a fresh key reaches the
   server (node appears Connected).
2. Road exit: phone off-LAN with exit `athanor-node-01` → `ifconfig.me`
   returns the home public IP.

## Relations

- Consumes: `feat/headscale-setup` T3 (road test executes from the phone).
- Coordinates: `fix/cilium-gateway-upstream` (shares Envoy, different
  defect — do not merge lanes).
- Followed by: DERP-own decision task.

## Log

- L1 (2026-11-02): tracker opened from headscale-setup session. DoH
  proves public DNS live (edge 172.67.146.79/104.21.79.148); tunnel lane
  target confirmed as external-gateway:443 (same HCM, no bypass);
  defect isolated to upgradeConfigs; options A/B framed; implementation
  explicitly NOT authorized from this lane.
- L2 (2026-11-19): lane rebased onto forgejo/main `b00060640` (integrity
  PASS). Fase 0 discriminated: tunnel is dashboard-managed (only
  `portfolio.athanor.fyi` published); CNAME points at the correct UUID
  (`3201f5f1-...`) — B discarded; 59 restarts are edge flap (`Exit 255`),
  not config crash — C discarded. A confirmed: local ConfigMap has the vpn
  rule but `run --token` makes the edge config authoritative.
- L3 (2026-11-19): human published `vpn.athanor.fyi` as a dashboard route
  (origin initially Gateway :443). Edge reloaded; external view moved from
  404 catch-all to 502.
- L4 (2026-11-19): PRs #691/#699 added Gateway CIDRs (ClusterIP + VIP) to
  the cloudflared CNP. Both merged green; both failed to fix the 502.
  Hubble with the real pod identity showed `to-proxy FORWARDED` + 3x SYN
  with no SYN-ACK — the Gateway L7 hairpin
  (`docs/research/postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md`),
  not policy. Falsification recorded: hubble FORWARDED is not delivery.
- L5 (2026-11-19): decisive probe against `headscale:8080` with cloudflared
  identity gave `EGRESS DENIED` (ID:86667 -> 82368). PR #727 added matched
  Tier-0 peers on both CNPs (cloudflared egress + headscale ingress);
  post-reconcile probe = 200 in 8ms. Human changed the dashboard Service
  URL to `http://headscale.headscale-system.svc.cluster.local:8080` (no SNI,
  TLS defaults). Edge config version=4. GATE VERDE: hackertarget CF-RAY CDG
  returns 200 on `/` (text/html) and `/health` (application/health+json);
  zero tunnel errors. Firma `server: envoy` no aplica: el bypass directo a
  headscale no pasa por Envoy. TIL: `2026-11-19-hubble-forwarded-is-not-delivery.md`.
- L6 (2026-11-19): Fase 2 DERP — commit `ca161a93`
  (`feat(headscale): stack upstream Tailscale DERP map`) on local branch
  `fix/vpn-derp-public`, rebased over forgejo/main `7d4716b5f`.
  `derp.urls = https://controlplane.tailscale.com/derpmap/default`
  (upstream probed 200, 16KB, regions nyc/sea/sao/ord/...); embedded region
  999 stays. L1-L4 green (kustomize 4|0, kubeconform 25/0 invalid).
  BLOCKED: push rejected by Forgejo — `refs/pull/734/head` advertises
  `0000...` (object missing server-side), breaking negotiation for SSH push,
  API branch creation and every transport. Repair attempted via API
  (PATCH/POST git/refs, PUT contents, branches endpoint) — API exposes no
  ref write. Road-test with the phone remains pending until this lands.
- L7 (2026-11-19): Fase 3 docs — TIL above + index. No new postmortem: the
  root mechanism is already canonical in
  `docs/research/postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md`; this
  lane adds a TIL with the hubble `FORWARDED` discriminator, not a duplicate.
- L8 (2026-11-22): TLS-E2E lane (ADR-136 superseded by ADR-137/138).
  headscale v0.29.4 shares tlsConfig between HTTP and gRPC; operator v0.6.1
  gRPC is insecure-only (upstream `infradohq/headscale-operator#144`, filed by
  aner-dev) → TLS-in-headscale impossible. HAProxy TCP-mode TLS front in
  headscale-system terminates the wildcard (VIP .245, LB pool + L2) and
  forwards opaque TS2021 to headscale:8080; operator gRPC untouched. PR #819
  merged; independent verifier found 4 blockers (digest field, LB labels,
  rules.http on :8080, cloudflared egress) — all fixed and re-verified PASS.
  LIVE GREEN: Certificate Ready, 2 HAProxy pods Ready 0 restarts, Service
  LB 192.168.100.245, Blocky vpn -> .245, openssl shows LE wildcard,
  https://vpn.athanor.fyi/health via .245 = 200 in 6.8ms. One URL LAN+road.
  Pending: phone re-enroll (node 5 offline) to confirm via the app.
- L9 (2026-11-24): PHONE ENROLL COMPLETE. Node 6 `honor-x6a-plus-1` 100.64.0.3
  registered via `headscale auth register --auth-id hskey-authreq-... --user anerleon`
  (NOTE: auth register --user is a STRING username, NOT a numeric ID unlike
  preauthkeys create --user uint). App showed "Connected" on vpn.athanor.fyi
  with ControlURL http://192.168.100.244; all peers visible (4/5/6/1/2).
  Root cause of the 6h of failures: CF Tunnel (L7) strips the TS2021
  `Upgrade: tailscale-control-protocol` header — proven by controlled probe:
  phone -> .244 with Upgrade = 400 (header arrives), phone -> public tunnel
  with Upgrade = 500 + "no upgrade header" warning (header lost). HAProxy .245
  (mode tcp) DOES preserve it (400 from phone, no warning). So: LAN enrollment
  via .244 works TODAY with full data-plane features (DERP 29 regions, subnet
  routes autoApproved on node 4, exit node tag:exit) — NO VPS needed for LAN.
  Road/off-LAN still needs the VPS L4 (same haproxy.cfg copied verbatim).
  ADB input text corrupts strings on this Honor; key/URL paste via Termux
  clipboard (termux-clipboard-set over SSH) works for the auth-key field.
  SSH into Termux requires alias `honor` + IdentityAgent=/tmp/phone-agent.sock.
  TIL: docs/til/2026-11-24-tailscale-mobile-enroll-discriminators.md.
  Remaining user taps: "Use Tailscale subnets" toggle + exit node selection
  in the Android app (Compose switches did not respond to adb input tap).
- L10 (2026-11-24): FULL TAILNET FEATURES VERIFIED from phone (node 6).
  Subnet routes: phone reached 192.168.100.242:4000 = 200 (LAN services via
  tunnel). DERP: 29 public regions in netmap. Exit node: host node 4 had
  ExitNodeOption=False / Serving empty because `tailscale set` was never run
  with --advertise-exit-node; fixed by human via
  `doas tailscale set --advertise-exit-node --advertise-routes=192.168.100.0/24`.
  Then node 4 Serving(Primary)=0.0.0.0/0, ::/0, 192.168.100.0/24; app showed
  athanor-node-01 in the EXIT NODE selector after a map refresh; final proof:
  phone public IP = host public IP = 45.239.62.196. Phone UI: Connected on
  vpn.athanor.fyi, ControlURL http://192.168.100.244, all peers visible,
  EXIT NODE athanor-node-01, Allow LAN access ON. Road/off-LAN still requires
  VPS L4 (CF Tunnel strips TS2021 Upgrade — L9); LAN coverage is 100%.
