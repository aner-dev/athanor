# haproxy-vps-edge — ODD feature doc

Objective: give the future VPS a byte-preserving L4 edge (HAProxy `mode tcp`)
for the Headscale control plane, so one phone tap from the street reaches the
tailnet + LAN. No HTTP parsing on the edge, no TLS termination there, no logs.
VPS purchase is the only live blocker; architecture + templates land first.

## Specs

- S1 — User verbatim (election): "la VPS la voy a aprovechar al maximo, aun nose todo el potencial y functionality que puede darme. ASi que, segun ese approach de explorar su potencial al maximo, HAProxy elected?"
- S2 — User verbatim (guide): "crea la docs/ de human guide explanation, quiero entender arquitecturalmente esta HAProxy integration y tener a un agente explicandomela. Y hace eso ahora."
- S3 — User verbatim (lane): "crea el worktree y commiteá el ODD que yo ejecuto en sesion paralela"
- S4 — Architecture verdict (locked 2026-11-16): HAProxy `mode tcp` elected over realm/nginx-stream for long-term potential (L4 today + L7/SNI/ACLs/health tomorrow, no forwarder migration). Runner-up realm stands for a forever-single-purpose box only. Reference: `.agents/skills/vps-audit/references/l4-edge.md`.
- S5 — Non-negotiables: `vpn.athanor.fyi` DNS-only (grey cloud, never orange); fresh noise/db material on the VPS (never copy SQLite); re-enroll every node with fresh single-use keys; secrets only via SOPS/ESO, never printed; no `Upgrade` parsing, no edge TLS termination, no access logs.

## Tasks

- [x] T1 — ODD doc + human guide as first commit (covers S1/S2/S3). Route: direct-inline (two docs, no code). Checks: branch from `forgejo/main`, base-integrity clean, commit GPG-signed + Signed-off-by. Commit: this one.
- [x] T2 — HAProxy template + systemd unit + firewall plan (covers S4/S5). Route: inline. Variables for VPS IP/hostname, no secrets in git. Checks: `haproxy -c -f` syntax green on template, unit hardening flags present, firewall default-deny + 443/TCP only. Parked: no VPS data needed for the template shape. Delivered in `hosts/vps-edge/` (template, unit, nft template, README with the transcript). Commit: pending this slice's sha — recorded in L3.
- [ ] T3 — Local byte-preservation proof (covers S5). Route: inline, no VPS. Two endpoints + `POST /ts2021`-style Upgrade through the template; assert backend sees the header intact. Checks: pass/fail transcript in Log.
- [ ] T4 — Live cutover (needs VPS). Route: human-lane. DNS-only record, remove tunnel ingress for the hostname, install headscale + haproxy on VPS, re-enroll all nodes, verify `nodes list` + `list-routes` + road exit, decommission `.244:80` + host forward + old keys. Checks: road exit shows VPS egress IP.
- [ ] T5 — Cilium upstream issue (needs human "publicá"). Route: human-lane. Draft ready (`/tmp/cilium-issue.ll9NKA3D/body.md`), dup-search clean, form `feature_template.yaml` honored, agent account `aner-dev`. Checks: returned URL + readback.

Scope: VPS edge for headscale only. Explicitly OUT: arr-stack egress (gost lane owns it, decoupled), DERP exposure (follow-up after road green), OIDC, Blocky split-DNS H3.
TDD: T3 is the RED/GREEN gate (proof before cutover). Delivery: `ask-on-risk`. Branch: `feat/haproxy-vps-edge` (private, no upstream); this doc is first commit, rides the PR to main.

## Log

- L1 — User (2026-11-16) verbatim kickoff: "ok, pero entonces debemos si o si esperar a que tenga la VPS paga? o podemos empezar el rationale del ODD y la arquitecture de esta HAProxy integration ahora?" + "si, pero tambien crea la docs/ de human guide explanation, quiero entender arquitecturalmente esta HAProxy integration y tener a un agente explicandomela. Y hace eso ahora. crea el worktree y commiteá el ODD que yo ejecuto en sesion paralela"
- L2 — Election (2026-11-16): HAProxy `mode tcp` elected for max-potential VPS approach (S1); recorded in `.agents/skills/vps-audit/references/l4-edge.md`. Worktree `~/workspaces/homelab.feat-haproxy-vps-edge` created off `forgejo/main@7453b1fe`.
- L3 — T2 (2026-11-16, inline): `hosts/vps-edge/` created with `haproxy.cfg.template` (`mode tcp`, `${VPS_EDGE_BIND}`/`${VPS_TS_BACKEND_ADDR}`), `haproxy-edge.service` (non-root, `CAP_NET_BIND_SERVICE` only, 17-flag hardening assertion), `firewall.nft.template` (default-deny in/forward, 443 public, 22 from a rendered `${VPS_SSH_SOURCES}` set, zero `log` statements), `README.md`. Evidence, each check with a negative control because "no output" and "no findings" look identical: rendered cfg → `haproxy -c -f` on `haproxy:3.1-alpine` exit 0; broken cfg (missing `default_backend`) → `[ALERT] ... unable to find required default_backend` exit 1. Rendered nft → `unshare -rn nft --check -f` exit 0; unbalanced rule → `syntax error, unexpected end of file` exit 1. Unit assertion → 0 missing; stripped unit → 3 MISSING exit 1. `systemd-analyze verify` NOT run (no systemd on the workstation) — first post-purchase step on the VPS, recorded in the README. Decisions recorded rather than assumed silently: systemd host, headscale on `127.0.0.1:8443` owning TLS, no PROXY protocol (peer appears as loopback, intentional per S5), no `PrivateUsers=yes` (it would drop `CAP_NET_BIND_SERVICE` over the host netns and break the `:443` bind). Finding for the human: S4 cites `.agents/skills/vps-audit/references/l4-edge.md`, which exists neither here nor on `forgejo/main` — the L4 rationale currently lives only in S4 and the guide; authoring that skill is out of T2 scope.
