# ODD: feat/navidrome — Navidrome music lane deployment (with library)

Status: Active. Branch: `feat/navidrome` (base `forgejo/main`).
Worktree: `~/workspaces/homelab.feat-navidrome` (registered). Fresh session starts here: read this file until `## Log` before any edit.
Lane: pure k8s envelope (no CNP/Gateway edge changes beyond the qui mold copy); qBit stays frozen pre-VPN, untouched.
TDD: disabled (manifests/docs; verify by effect, never invent RED). Delivery: `ask-on-risk`.

## Specs

- S1 (paper, `odd/tasks/navidrome.md`): Navidrome is the self-hosted music server (Subsonic/OpenSubsonic, Go+React, SQLite); player is transport only, metadata from tags + harness notes. Deploy ONCE with a library — empty RO library has zero value and risks CrashLoop on missing `ND_MUSICFOLDER`.
- S2 (verdict, `docs/research/navidrome-server-selection.md` 2026-11-13): Navidrome titular over LMS/Gonic/Ampache/others. SQLite-only fits single-node; Subsonic+OpenSubsonic verified; `works`/`movements` API gap (PR #5659 open) is non-blocking by design. `epoupon/lms` is the only relevo (re-evaluate if a client needs work-grouped browsing); Gonic is contingency.
- S3 (upstream, verified 2026-11-13): config via `ND_`-prefixed env (`ND_SCANNER_SCHEDULE`, ≥v0.55; old `ND_SCANSCHEDULE` dead). No PUID/PGID — image runs as the given `user:`; `568:568` must own `/data`; `EnforceNonRootUser` on; `/music` RO. Sources: navidrome.org docs + website #427 + issue #531.
- S4 (scope slice): chartless app-template 5.3.0 per ADR-113 (no upstream chart; tag+digest read from registry at authoring, never `:latest`); `568:568`+`fsGroup`+`UMASK 002`+`Recreate`+probes `/ping`; `/data` sqlite PVC `longhorn-strict-local` 1–2Gi + `keep` + group `navidrome`; `/music` = `subPath media/music` RO off the shared claim; scanner `ScanOnStartup=true` at deploy, `Schedule 0`, `PurgeMissing: never` while Lidarr moves files; Route `navidrome.athanor.local` internal-gateway/websecure + CNP `fromEntities: [ingress] → 4533` + family lane `media → 4533`; egress DNS-only (no Deezer/Last.fm/Spotify agents v1); secrets NONE by design (admin minted in `navidrome.db`); no metrics expected (no `VMServiceScrape`).
- S5 (explicit NON-goals v1): cross-ns PVC mount; second RWX music PVC; fake test albums in Retain library; `PurgeMissing` delete; `default` RecurringJob group; reverse-proxy-auth; SOPS under `apps/`; any qBit/VPN change (frozen lane, hands off).

## Tasks

- [ ] T0 — Seed `media/music` (human/ops, pre-deploy): create dir + place starter FLAC set (real albums, classical vertical first); owner `568:568` readable; acceptance: dir non-empty, no fake test albums. Deploy NEVER lands on an empty library (S1).
- [x] T1 — HelmRelease envelope: `apps/media/navidrome/base/` (helm-release, kustomization, storage pvc-data, security empty-by-design note, README). Tag+digest from registry at authoring; `ND_*` env per S3 (`ND_SCANNER_SCHEDULE`, `ND_SCANNER_PURGEMISSING` as paper); probes on `/ping`. Checks: L1 signal exit 0; L2/L3 kubeconform valid; `check-values-subset.sh` GATE pass; secrets-contract PASS (expects zero refs).
  - **DONE** commit `9b530b78`. Image `deluan/navidrome:0.64.2` digest `sha256:38dc2727…ee52` (registry read at authoring; image ships no `User:` — verified with `crane config`). `/data` = chart-provisioned `longhorn-strict-local` 2Gi + `keep` + label group `navidrome`; `/music` = `existingClaim qbittorrent-data`, `subPath media/music`, `readOnly: true`; `/tmp` emptyDir so `readOnlyRootFilesystem: true` holds. No `security/` dir: zero credential refs by design (admin minted in `navidrome.db`). Evidence: L1 4 v0 / L2 13 valid 0 invalid / subset guard OK (4 HelmReleases, 0 NEVER keys) / payload-contract `PASS`.
- [x] T2 — CNP + Route + reference-grant (copy qui mold verbatim): `apps/media/navidrome/base/networking/` (cnp ingress 4533, route-http, reference-grant). Checks: L1-L3 green; route resolves via Blocky `.242` → `.241` (dig, read-only).
  - **DONE** commit `41d0d6af` (manifests + gates). `fromEntities: [ingress]` (identity 8, never cilium-envoy labels) + family lane `namespace media → 4533`; route `navidrome.athanor.local` on `internal-gateway/websecure`, no `timeouts:` block (streaming). Egress absent on purpose: baseline default-deny + `ccnp-coredns` own DNS (ADR-081 corollary 5). **DNS resolution NOT verified** — that check needs the live cluster and is folded into T4.
- [x] T3 — sqlite backup provisional: Longhorn snapshots + weekly S3 for `navidrome.db` (playlists/starred/playcounts NOT regenerable); RustFS verdict stays OPEN with follow-up line in README (never silent). Checks: RecurringJob group `navidrome` (never `default`), `keep` on PVC.
  - **DONE** commit `705c27ca`: `navidrome-daily-snapshot` (`0 3 * * *`, retain 7) + `navidrome-weekly-backup` (`0 4 * * 0`, retain 4), `concurrency: 1`, per-app group reached through the PVC label (no class-wide selector). Pin-free `../base/storage` wired from `production/`. RustFS logical-dump question recorded in `apps/media/navidrome/base/README.md` §Backups.
- [ ] T4 — Scanner verify by effect (post-merge, with library): `Album Artist` grouping + `Various Artists`/`COMPILATION=1` on real albums + classical `work` tags distinguishable; Tempus (Android) + Supersonic (desktop) save AND load queue; subtracks not recommended (no resume). Probe hardlink path unaffected (D2): `ln complete/x media/.probe` same inode, then remove.
- [ ] T5 — Close + PR: fresh-session review, push + `gt` PR need human unlock (OpenBao/KeePassXC per-op); merge from `gt` PR only. Record commit SHAs in Log.

## Checks applicable to every task

`scripts/validate-kustomize.sh` (L1, exit 0) → `scripts/validate-kubeconform.sh` (L2/L3, 0 invalid) → `check-values-subset.sh` GATE (no `networkpolicies` key) → `validate-secrets-contract.sh` (expects zero secret refs by design) → `check-base-integrity.sh --base forgejo/main` before push. Priority: stateful pods `app-stateful`. Probes on real endpoints. Image tag pinned exact (+digest). No `Co-Authored-By`, every commit `git commit -S -s`.

## References (read before writing manifests)

- `odd/tasks/navidrome.md` (paper decisions — free to change until manifests land).
- `docs/research/navidrome-server-selection.md` (verdict + scout + fact-check + upstream keys/UID).
- Skills: `workload-decision-review` (WHAT verdicts), `app-template-workload` + `helmrelease-baseline` (envelope), `design-cilium-policy` (CNP), `k3d-local-dev` (disposable validation if needed).
- Molds to copy: `apps/media/qui/base/networking/` (route/cnp/reference-grant).
- Standards: `storage-management.md` Q2 (`/music` producer-owned, no backup), `kustomize-overlays.md` (base=shape), ADR-113 (vehicle), ADR-085 (identity), `hardware-limits.md`.

## Log

- L1 — 2026-11-13 (parent session): paper + research + verdict done; branch `feat/navidrome` cut from `forgejo/main`, worktree registered. Fresh session executes T0→T5 in order. T0 needs human hands (seed). Push/`gt` PR need human unlock. qBit/VPN lane frozen — do not touch.
- L2 — 2026-11-13 (execution session): T1→T3 implemented and committed in three reviewable work units (`9b530b78`, `41d0d6af`, `705c27ca`), all GPG-signed + `Signed-off-by`. Routes: T1/T2/T3 inline (single area, envelopes copied from the qui mold; no writer trigger fired — nothing independent). TDD: disabled per header, verified by effect + the house gate scripts instead of invented RED.
- L3 — gates observed on the slice: `validate-kustomize.sh apps/media` PASS 19/0, `validate-kubeconform.sh apps/media` 89 valid 0 invalid, `check-values-subset.sh apps/media` 0 NEVER-key hits, `validate-secrets-contract.sh` payload gate PASS (0 errors/warnings). `check-base-integrity.sh --base forgejo/main --all` PASS.
- L4 — base integrity: branch was 2 commits behind `forgejo/main` at first commit time (fork `600a796f`, base `1f366a7d`), no file overlap. Evidence: `git rev-parse @{u}` → `fatal: no upstream configured` ⇒ **private** ⇒ rebase allowed (update-strategy rule 4). Rebased onto `forgejo/main`; SHAs above are post-rebase and still signed.
- L5 — still open, by design: **T0** (seed `media/music`, human hands on the Longhorn claim, owner `568:568`) and **T4** (scanner/client verify by effect, needs the merged deploy): the app is deliberately NOT yet deployable-with-value, so the PR carries manifests only. Delivery strategy `ask-on-risk` unaffected: 3 slices, well under the review budget measured against `forgejo/main`.
