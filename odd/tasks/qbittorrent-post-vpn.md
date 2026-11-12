# ODD: feat/qbittorrent post-VPN — resume seed (frozen 2026-11-10)

Status: SEED. Branch for this work does not exist yet — create it at resume
(`feat/qbittorrent-post-vpn`, `--base forgejo/main`). This file is the
handoff; the frozen history lives in `odd/tasks/qbittorrent-server.md`
(L5 verdicts, L6 freeze). Read that file until `## Log` before any edit,
then this file.

## Why this exists

User verbatim (2026-11-10): "voy a torrentear masivamente/high-throughput
cuando compre la VPN" + "dejamos fixed que todo lo siguiente es
'post-VPN buying'?". Pre-purchase fixes are ROI-negative: gluetun cannot
run without provider credentials, the kill-switch has no runner, and the
5-movie ROI slice needs no code. Everything below waits on the purchase.

## State at freeze (live-proven 2026-11-10)

- 60Gi Longhorn volume `qbittorrent-data` attached healthy; `layer-05-apps`
  at merge #372. WebUI serves (HTTP 401 auth challenge, s6 init done).
- Pod 1/3: `qbittorrent` + `pf-update` running, `gluetun` CrashLoop
  (`VPN provider name is not valid for Wireguard` — no S5 credentials).
  HelmRelease `qbittorrent` stays Unknown until gluetun runs.
- ESO `qbittorrent-secrets` synced; qbit auth NOT yet wired into the
  container (runs on ephemeral session password). Gluetun keys deferred.
- Merged: #356 (slice), #362 (production passthrough), #363 (PVC labels),
  #364 (PSS privileged), #372 (60Gi), #373 (writable /run, LSIO root),
  #374 (gluetun root uid + NET_ADMIN restore, s6 caps), #375 (this freeze).

## Pending decisions (in order)

### D1 — VPN provider (paper, do FIRST, zero cluster risk)

- Criteria (from S5): monthly ticket (never annual upfront), WireGuard
  support, port-forward support, published tunnel range (needed for
  `FIREWALL_OUTBOUND_SUBNETS`, must not overlap the tunnel or PF NAT-PMP
  dies — gluetun#3013 precedent).
- Candidates: gluetun accepts `airvpn, custom, fastestvpn, ivpn, mullvad,
  nordvpn, protonvpn, surfshark, windscribe` for WireGuard. Pick by the
  criteria above, re-verified against the provider docs immediately before
  buying — do NOT copy a stale recommendation.
- Output: provider name + plan + tunnel range + PF docs link, recorded here
  before any manifest edit.

### D2 — `/data` mount: single mount vs subPaths — DECIDED Option A (2026-11-11)

- Fact: hardlink probe FAILED post-#374 — `ln` across subPath mounts gives
  `EXDEV` (same device, different vfsmount). S3's subPath-per-role design
  defeats the Q2e hardlink goal that *arr imports need.
- Verdict: **Option A** — single mount of the whole PVC at `/data`, plain
  subdirs (`torrents/incomplete|complete`, `media`). Hardlinks work.
  Confirms L0.5 single `media` ns + ADR-114 single PVC `longhorn-media-retain`;
  clarifies `arr-stack-standards.md:7` (subPath as dir layout, not three
  volumeMounts — the mounts were the EXDEV cause).
- Backup-policy note: RecurringJob snapshots are volume-granular, so
  `incomplete/` churn rides along either way (`recurring-jobs.yaml:20-23`);
  per-dir policy is doc-only until a qBit cleanup cron lands.
- Implemented: `apps/qbittorrent/base/helm-release.yaml` (`data` single
  `/data` mount + `init-data-dirs` mkdir/chown 568:568/chmod 775, reuses
  pinned python image). Lands with the purchase slice (single pod restart).
- Option B (rejected): keep subPaths, accept copy-instead-of-link. Slower,
  more I/O, defeats Q2e.

### D3 — Secret wiring (purchase slice)

- Add gluetun provider keys to `secrets/contract.yaml` (human applies via
  `secret-contract-proposal` block) → `mise run bao:converge` →
  `bao:audit --live` → wire `secretKeyRef`s (gluetun creds + qBit
  `QBIT_USERNAME`/`QBIT_PASSWORD`, names only in values per S8).
- Agent NEVER writes `secrets/contract.yaml`.

### D4 — Kill-switch re-proof (needs gluetun running)

- Pre-purchase effect (no DNS, no IP-literal egress) is unattributed —
  gluetun wasn't running and the CNP world-443 rule looked ineffective.
- With provider live: assert tunnel up + forwarded port in
  `/tmp/gluetun/forwarded_port`, then prove blocked egress with tunnel down
  (kill-switch = the purchase gate, S5 blocking mode, never disabled).

### D5 — Throughput sizing (massive torrenting)

- 60Gi covers the 5-movie ROI slice only. `allowVolumeExpansion: true` is
  set — expand online when the burst math lands; record the target size
  here before expanding.

## First tasks at resume (in order)

1. D1 provider homework → record verdict here.
2. D2 mount verdict → implement with D3 in ONE purchase slice.
3. D3 purchase + wiring → gluetun Running → HR Ready.
4. D4 kill-switch proof → T5 close (WebUI/hardlink/kill-switch green).

## Checks applicable to every task

`scripts/validate-kustomize.sh` → `scripts/validate-kubeconform.sh` →
`check-values-subset.sh` GATE → `check-adr.sh` only if `docs/adr/**`
touched. Every commit `git commit -S -s`, no `Co-Authored-By`. Push to
`forgejo` only, PRs via `gt` with the template body-file.
