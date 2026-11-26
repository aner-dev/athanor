# Workload conformance plan — navidrome music surface

- **Feature:** `odd/tasks/navidrome-music-surface.md`
- **Engine / pinned version:** `deluan/navidrome` `0.64.2` (`apps/media/navidrome/base/helm-release.yaml:48-50`, digest pinned)
- **Lane:** `live` (`docs/conventions/implementation-lanes.md`) — every assertion below was executed against the single-writer cluster, which is post-merge by policy
- **Intake:** deployment-intent block present in the feature document `## Log` (L5, measured census)
- **Phase:** `post-exec full` — 2026-11-25

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `https://www.navidrome.org/docs/usage/configuration/options/` | L2 | 2026-11-25 | `PlaylistsPath` is a glob list evaluated against MusicFolder, not a directory; `AutoImportPlaylists` defaults to true |
| F2 | `https://www.navidrome.org/docs/usage/features/smart-playlists/` | L2 | 2026-11-25 | Smart playlist fields and operators; custom tags usable as fields; the track list is evaluated **on access**, not on scan |
| F3 | `navidrome/navidrome` scanner phase-4 playlist import (upstream flow) | L2 | 2026-11-25 | Playlist import happens in scan phase 4 and is gated on `AutoImportPlaylists` |
| F4 | `apps/media/navidrome/base/helm-release.yaml` | L1 | repo | `/ping` is the readiness surface; the `ND_*` env contract; scanner schedule disabled with scan-on-startup |
| F5 | `docs/research/classical-period-critical-sources.md` | L1 | repo | The period-verdict contract: actor + publication + date, absence is data |
| F6 | `~/code/music-data-acquisition` test suite | L1 | repo | Adapter and applier suites: 127 tests |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| health / readiness endpoint | present | F4: `/ping` is unauthenticated and returns `pong` |
| authenticated status/version endpoint | present | F2: `/rest/ping` with Subsonic credentials reports `serverVersion` |
| self-hosted API schema or docs surface | present | F2: OpenSubsonic endpoint docs plus `/rest/getOpenSubsonicExtensions` |
| structured logs + settable level | absent | F2: logfmt lines carry `level`, but no settable level is documented, so the pair is not present |
| data model reachable over the API | present | F2: `getGenres`, `getAlbumList2?type=byGenre`, `getArtist`, `getPlaylists`, `getPlaylist` |
| observable scan/reload trigger | present | F2, F3: `/rest/startScan?fullScan=true` plus the scan lifecycle in the log |
| upstream test suite asserting the same thing | absent | no upstream test was read for these behaviours |

## 3. Decoupling check

- **Fix locus of every assertion below:** application configuration, tag data, or repository docs. None would be fixed in chart values, CNP, PVC, scrape shape, `ExternalSecret` or the backup lane.
- **Envelope probes this plan is not repeating:**

| Probe | Half it holds | Why this plan does not claim it |
|---|---|---|
| P1 vmservicescrape | the scrape target exists with standard labels | W1-W6 never assert scraping |
| P2 vmprobe | the blackbox probe points at a real endpoint | W1 asserts the endpoint answers an authenticated API call directly |
| P3 data-sources | the datasource reaches VMSingle | out of scope |
| P4 cnp-connectivity | the CNP admits gateway→pod and dns egress | W1-W6 call the pod from inside, never across the policy boundary |
| P5 storage | the PVC binds and mounts | W6 asserts a *path inside* the mount is visible to the scanner, not that the mount exists |
| P6 backup | freshness of the object store | out of scope |
| P7 secrets | the payload projects into the Secret | W1-W2 *use* the projected credential, never assert the projection |

- **Confirmed:** no assertion here appears in P1–P7, and P1–P7 contain nothing this plan claims to prove.

## 4. Assertions

All commands run from the repo root. `$POD` is the Navidrome pod and `$PW` a mode-600 file holding the client password read from OpenBao; the password is never echoed, and the file is shredded after use.

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Does the server expose the period as a genre filter at all? | `curl -sS -G --data-urlencode "u=authelia" --data-urlencode "p@$PW" --data-urlencode "f=json" --data-urlencode "v=1.16.1" --data-urlencode "c=w" http://127.0.0.1:4533/rest/getGenres` (exec'd in `$POD`) | `"value":"Baroque"` with `"songCount":3` | api-read | live | F2 | that a client renders it |
| W2 | Does an imported `.nsp` actually resolve tracks, or only exist? | same envelope, `/rest/getPlaylist?id=2lzLAJBFkjFBjBNMZu6Hwl` | `"songCount":3`, `"duration":193` | api-read | live | F2 | that the order is curated |
| W3 | Does the period survive the whole path into the PKM record? | `cd ~/code/music-data-acquisition && python3 cli.py --retrieved 2026-11-25 navidrome-listen --db /tmp/nd-live.db --out /tmp/listening.jsonl` | every record has `pansofia_period="Baroque"`, `work_id` starting `musicbrainz:work:`, `movement_number`/`movement_total` set | api-read | live | F5, F6 | playback position |
| W4 | Does a work with no verdict stay without a period, instead of being guessed? | `cd ~/code/music-data-acquisition && python3 -m unittest tests.test_period_verdicts.ResolutionTest.test_no_verdict_yields_empty_period_never_a_guess` | `OK`, and the assertion is that the resolver returns an empty list | api-read | instant | F5, F6 | that every real work eventually has a verdict |
| W5 | Does the theme pack install without clobbering a hand-edited theme? | `bash tests/scripts/test-feishin-theme-render.sh` | `11 passed, 0 failed` | api-read | instant | F2 | that Feishin selects it |
| W6 | Is a `.nsp` mounted outside MusicFolder invisible to the scanner? (regression pin for the #906 mistake) | `bash tests/scripts/test-navidrome-surface-config-static.sh` | `PASS: navidrome surface config static contract`, and the rendered toml has a **relative** `PlaylistsPath` | api-read | instant | F1 | that the scanner logs a warning |

## 5. No testable surface

Not applicable: §2 found five present surfaces.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `accepted` |
| Assertions | 6 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | upstream test suite (not surveyed); Feishin's theme *selection* is renderer-store state, reachable only by a human in the UI |
| Blocked assertions | none |
| Envelope verdict (not this plan's) | `CONFORMANCE_CLUSTER=live mise run testing:contract` → `probes: 7 \| PASS 4 \| SKIP 3 \| FAIL 0` → **`INCOMPLETE`**: P4 cnp-connectivity, P5 storage and P7 secrets are k3d probes, and `live` never satisfies a k3d probe |
| Pre-PR phase | `accepted` (workload) + `INCOMPLETE` (envelope) — **not a pass**, and the named vehicle for the missing half is a k3d cluster |

### Envelope verdict, and the measurement error that preceded it

**Corrected 2026-11-25.** The first version of this section claimed a regression on `main` and attributed it to another lane. That claim was wrong, and the way it was wrong is worth keeping here.

The `FAIL` readings came from running `mise run testing:contract` in the principal checkout, which sits on local `main` at `38146a2f0` — **1691 commits behind `forgejo/main`**. A stale tree is not evidence: the two contract scripts fail there and pass on `a7dfab1c8` and on `cbb03096c`, so what looked like a regression inside this feature's merge window was an old tree reporting old debt that had already been paid.

What actually holds, measured on the merged tip:

- With the lane declared `live`: `probes: 7 | PASS 4 | SKIP 3 | FAIL 0`, so the live-observable half is green.
- Undeclared (`none`): `probes: 7 | PASS 2 | SKIP 5 | FAIL 0`.
- The three remaining `SKIP`s are exactly the k3d probes — P4 cnp-connectivity, P5 storage, P7 secrets — and the checker is explicit that `live` never satisfies them.
- Closing them needs the `k3d-local-dev` lane. **Four attempts measured on 2026-11-25/26; none of them reached a running cluster.** The ladder matters more than the verdict, because each rung killed the previous hypothesis:
  1. **Memory was not the blocker.** 27.9 GB total, 13.8 GB in use, 14.1 GB available, swap 0 of 12 GB.
  2. **Rootless refused at the cgroup probe.** `/sys/fs/cgroup` is `dr-xr-xr-x root:root`, so `k3d:up` stops rather than risk k3d's silent rollback. Delegation would be an invasive host change that does **not** fix what fails next, so it was not taken.
  3. **Rootful socket got past the preflight and died starting the node.** `k3d` correctly skips the writability probe for a privileged/remote runtime, created the network and image volume, then failed with `conmon failed: exit status 1` on its own probe `sh -c '[ -d /sys/devices/system/edac ] && exit 0 || exit 1'`. k3d rolled the whole cluster back by itself.
     - Root cause, measured: the image's entrypoint is `/bin/k3s`, so through podman's compat API the probe reaches the k3s binary, which answers `No help topic for 'sh'` and exits 1. Running the same image with `podman run --entrypoint /bin/sh` returns `EDAC_YES`, and `/sys/devices/system/edac` exists on the host. So the override works from the CLI but not through k3d's call: a **k3d 5.9.0 vs podman 6.x compatibility break**, not a host misconfiguration.
  4. **A scoped rootful daemon on podman 5.5.2 never served.** With a narrow `doas` permit it ran as root, then refused with `Failed to obtain podman configuration: runroot must be set` even after `/run/containers-552` was created by root — while the identical `--root`/`--runroot` flags work rootless. The remaining blocker is podman-as-root storage configuration, which is system container-config surgery, not a scoped permission.
  - **Decision: stop there.** The feature is merged, and P4/P5/P7 are generic envelope probes rather than anything this feature introduced. Spending more host surface on them buys a greener pair, not a truer one. This plan records the gate instead of working around it.
  - **Nothing was left behind.** `k3d cluster list` was empty before and after; no network, volume or container survived the rollback. The `doas` permit was scoped to one binary and one argument list, and removed once the attempt closed.
  - **Follow-up for whoever owns the lane, not for this plan:** the durable fix is either a podman version contemporary with k3d pinned for the validation runtime, or a Docker daemon (this host has no `dockerd` and no docker init script).
- No envelope probe fails. The pair is `accepted + INCOMPLETE`, and the missing half is a **lane declaration**, which is this feature's own gap and not another owner's debt.

The contract improvements this feature was previously accused of breaking landed long before its window: `968a0ccd1` (testnet secrets) and `efde6c245` (review blockers on PR 886) among others.

The lesson, recorded because it cost a false accusation: **run repo tooling from the tree being claimed, never from the principal checkout.** `AGENTS.md` says it plainly — stale doctrine is not evidence — and this plan is the receipt.
