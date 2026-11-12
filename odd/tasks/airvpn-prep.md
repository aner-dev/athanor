# AirVPN pre-purchase infra setup

Status: Active. Base: `forgejo/main` (post-#388 prowlarr, post-#408 qui-reload). Worktree: `~/workspaces/homelab.feat-airvpn-prep`.
Objective: land every integration change that does NOT need the purchase (secrets, ports). The purchase slice afterwards is: buy → seed keys → bind port → converge → live curl. No new behavior without credentials.

## Specs

- S1 (user verbatim): "aun no la comprare, pero seria optimo abrir un ODD slice para crear la 'infra setup' previo a eso?" → YES: this slice. Nothing here spends money or needs secrets.
- S2 (user verbatim): "airvpn es la elegida" → provider fixed. Facts locked (mem `airvpn-integration-research`): 5 static ports for new accounts (NOT 20), ports managed ONLY via Client Area `/ports/` (no API), WireGuard `:1637/UDP`, `.conf` re-issuable via generator API with key= (rotation is a UI act), jurisdiction = Italian sole proprietorship, NO independent audit found.
- S3 (sequencing): this slice touches `apps/qbittorrent/` (helm-release pf-update rewrite, CNP widening) — the SAME files pkm's D2 (`feat/qbittorrent-d2-single-mount`) is editing. Single-writer rule: rebase onto D2/post-vpn state at execution; if D2 lands first, rebase, never parallel-edit. No merge before base-integrity vs D2 tip.
- S4 (safety): every change here must be additive or docs-only. No provider env lands (ESO would fail → CrashLoop); no egress lane is REMOVED (51820 stays until the purchase slice cuts over). The secrets-shaped holes are specified as exact patches in-task, applied post-purchase.

## Tasks

- [ ] T1 — Doc corrections (S2): fix "20 static ports" → 5 and "port survives idle months" → lost on lapse in `odd/tasks/arr-stack-first-deployment.md:85,101`; record audit-absence explicitly next to the AirVPN election. Route: inline (2 small edits). Checks: rg both claims post-edit; check-adr n/a.
- [ ] T2 — pf-update rewrite (S4): current sidecar is a STUB (claims POST, only cats a file that never exists for AirVPN). Rewrite to: read static port from env (populated post-purchase from ESO), POST `setPreferences` (`listen_port`, `current_network_interface`, `random_port:false`, `upnp:false`) to qbit on start + on gluetun events; document why native-PF file + `UP_COMMAND` don't apply (native providers only: PIA/PP/PrivateVPN/Proton). Route: delegated writer (one file + focused test with mocked qbit endpoint). Checks: RED (stub posts nothing) → GREEN (POST observed); L1-L3 green.
- [ ] T3 — CNP additive widening (S4): ADD world egress `1637/UDP` next to existing `51820/UDP` (`apps/qbittorrent/base/networking/cnp.yaml`); 51820 removal belongs to the purchase slice. Route: same writer as T2. Checks: kubeconform + CNP dry-run; k3d connectivity unchanged for existing traffic.
- [ ] T4 — Contract proposal (S2): full `secret/data/host/agent/...` entry for gluetun (`WIREGUARD_PRIVATE_KEY`, `WIREGUARD_PRESHARED_KEY`, `WIREGUARD_ADDRESSES`, static `vpn_port`) in the human-applies format (secret-contract-proposal skill); human runs converge post-purchase. Route: inline proposal block. Checks: payload-contract gate passes on shape (names only); bao:audit AFTER human applies (purchase slice).
- [ ] T5 — Re-issue ritual script (S2): `scripts/airvpn-reissue.sh` — curl generator API with key from env (never committed), writes `.conf` to stdout path arg; documents monthly rhythm (extend day 25 only if queue >30% or ratios <0.5) + lapse consequence (ports lost). Route: inline script + test with fixture response. Checks: shellcheck-equivalent (bash -n + mocked curl test); no secret in repo.
- [ ] T6 — Hummingbird verification runbook (S2): workstation-only steps proving key/address validity pre-cluster (docs home: `docs/guides/`); explicitly NOT in cluster. Route: inline docs. Checks: peer review by execution (human runs it post-purchase, reports back).
- [ ] T7 — Gates + close: L2/L3 green, base-integrity vs D2-aware base, fresh-session review, merge. Purchase slice entry criteria recorded in Log on close.

## Log

- L1 (user verbatim): "aun no la comprare, pero seria optimo abrir un ODD slice para crear la 'infra setup' previo a eso?"
- L2: AirVPN integration research 2026-11-11 (mem `airvpn-integration-research`): provider fixed, purchase pending re-verification slice; pf-update stub + wrong-CNP-port + missing-provider findings all point at THIS slice, not the purchase.
- L3: base includes qui progress (#408 reload fix — sibling lane, disjoint surfaces, no action). pkm D2 owns `apps/qbittorrent/base/helm-release.yaml` edits concurrently — S3 sequencing recorded; T2/T3 rebase onto D2 tip before writing.
- L4: this doc is commit #1. Purchase slice (buy → seed → bind port → converge → live curl) opens only after T7 merges.
