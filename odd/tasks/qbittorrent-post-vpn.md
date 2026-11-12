# ODD: feat/qbittorrent post-VPN — resume seed (frozen 2026-11-10)

Status: SEED. Branch for this work does not exist yet — create it at resume
(`feat/qbittorrent-post-vpn`, `--base forgejo/main`). This file is the
handoff; the frozen history lives in `odd/tasks/qbittorrent-server.md`
(L5 verdicts, L6 freeze). Read that file until `## Log` before any edit,
then this file.

Namespace-migration slice authored on branch `feat/qbittorrent-ns-migration`
(manifests + docs only, nothing applied): see *Namespace migration* below.
D1/D3 (VPN purchase + secret wiring) are NOT in that slice.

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

## Namespace migration to `media` (authored 2026-11-11, NOT applied)

Why now: L0.5 puts the whole family in one namespace and ADR-114 forbids
cross-namespace claims, so the torrent plane cannot stay in `qbittorrent`
while Prowlarr already lives in `media`. ADR-117 (capability-class
privileged) exists because of this move: `media` was `enforce: baseline` and
cannot host gluetun's `NET_ADMIN`.

What the slice changes (all manifests, no cluster mutation):

- `apps/qbittorrent/{base,production}` → `apps/media/qbittorrent/{base,production}`
  (git mv), namespace retargeted to `media` in HelmRelease (`metadata` +
  `targetNamespace`), CNP, ExternalSecret and the 60Gi claim. The old
  `apps/qbittorrent/base/namespace.yaml` is deleted: one Namespace for the
  family, owned by `apps/media/base/namespace.yaml`.
- `apps/media/base/namespace.yaml`: `enforce: privileged` + `warn: restricted`
  (ADR-117) **and** `athanor.io/metrics-scrape: "true"`, which the qBit
  blackbox target needs and the family did not carry (Prowlarr has no
  /metrics, so the label was absent by design until a real target arrived).
- `apps/media/qbittorrent/base/networking/cnp.yaml`: same world lanes
  (443/TCP + 51820/UDP), empty ingress, media-family shape/comments.
- `apps/media/production/kustomization.yaml`: single layer-05 entry point for
  both bases + both pin-free RecurringJob overlays.
- RecurringJob group stays `qbittorrent` (never `default`); jobs keep
  `longhorn-system`.
- ExternalSecret store path UNCHANGED (`k8s/qbittorrent/qbittorrent`):
  renaming it needs the contract edit + converge + audit, so it is a human
  step, not a manifest diff.

### Human steps (in order, live cluster, do NOT delegate to Flux)

1. **`/data` claim surgery (data at risk — dry-run the diff first).** A PVC's
   namespace is immutable and `pvc-be004cc8-7bb2-4746-89ef-4e2a3a4e8d0d`
   (60Gi, `longhorn-media-retain`, reclaim `Retain`) is Bound to
   `qbittorrent/qbittorrent-data`. Cutover: scale the release down, delete the
   old claim, strip `claimRef` from the retained PV, create the new claim in
   `media` bound to that PV by `volumeName` (same name `qbittorrent-data`, so
   `persistence.data.existingClaim` keeps working), then let the release
   re-apply. Verify the mount and the hardlink probe (`ln` across
   `torrents/complete` → `media` must succeed) before declaring the move done.
   No in-manifest data move exists; there is nothing to invent.
2. **`/config` (5Gi chart-managed) does not follow either.** It is recreated
   empty in `media` (`longhorn-strict-local`), so qBit re-initialises: WebUI
   prefs, categories and the resume DB are lost unless copied deliberately.
   The old claim survives (`helm.sh/resource-policy: keep`) and must be
   deleted by hand afterwards.
3. **Longhorn group membership is NOT automatic** (live-proven 2026-11-11):
   the Volume for `qbittorrent-data` carries only
   `recurring-job-group.longhorn.io/default=enabled` although the PVC carries
   the `qbittorrent` group label, and **zero snapshots exist** for it. Same
   for `prowlarr` in `media`. The label copy does not happen for a PVC
   labelled after provisioning, so after the cutover apply step 2 of
   `docs/conventions/longhorn-recurring-jobs.md`:
   `kubectl label volumes.longhorn.io <resolved-volume> -n longhorn-system
   recurring-job-group.longhorn.io/qbittorrent=enabled`, then verify a firing
   (snapshot listed) — never assume the label took.
4. **Secrets (S8, names only):** the ESO stays on
   `k8s/qbittorrent/qbittorrent`. To reach the consistent
   `k8s/media/qbittorrent`, the human edits `secrets/contract.yaml`, runs
   `mise run bao:converge` and `bao:audit --live` — same ceremony as D3, one
   reshape of an existing path. Until then the qBit auth properties keep
   syncing from the old path into the new namespace (paths are logical
   labels, not namespace-scoped).
5. **Order matters:** the namespace/PSS/label change is what makes gluetun
   admissible; applying the moved manifests before the claim surgery leaves
   the pod on a missing claim (stay bound to the old claim by keeping the old
   claim alive until the PV is re-homed).

### Follow-up docs sweep (explicitly OUT of this slice's scope)

Stale path references left by the `git mv`, for a separate doc commit:
`docs/guides/arr-stack-pending-operations-analysis.md:8,11,15` (item 6 still
calls the L0.5 migration Open), `docs/guides/torrent-provider-criteria.md:139`,
`docs/guides/trash-guides-principles.md:34`, `.agents/skills/torrent-plane/SKILL.md`,
`.opencode/skills/workload-decision-review/SKILL.md`. Within this slice,
`apps/media/base/{README.md,helm-release.yaml,kustomization.yaml}` and
`apps/kustomization.yaml` were updated in the same change so no false statement
about the namespace, PSS level or metrics label ships with the move.

### Evidence gathered pre-window (read-only)

- `kubectl get pvc -n qbittorrent`: `qbittorrent-data` **Bound**, 60Gi, RWO,
  `longhorn-media-retain`; `qbittorrent` (/config) **Bound**, 5Gi,
  `longhorn-strict-local`.
- `kubectl get pv pvc-be004cc8-…`: RECLAIM POLICY **Retain**, STATUS **Bound**,
  claim `qbittorrent/qbittorrent-data` — the surgery in step 1 is viable.
- `kubectl get volumes.longhorn.io -l recurring-job-group.longhorn.io/qbittorrent=enabled`:
  **empty** → group membership inert (step 3).
- `kubectl get snapshots.longhorn.io -n longhorn-system`: no snapshot for
  `pvc-be004cc8-…` (matches the inert group).
- `kubectl get ns media`: `enforce=baseline`, no `metrics-scrape` — the two
  labels this slice adds.
- `kubectl get ns qbittorrent`: `enforce=privileged`,
  `athanor.io/metrics-scrape=true` — what the family must inherit.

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
