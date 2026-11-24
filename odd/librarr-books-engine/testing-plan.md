# Testing plan — librarr-books-engine (T1–T3, S4–S5)

- **Feature:** `odd/tasks/librarr-books-engine.md`
- **Engine / pinned version:** librarr `v1.5.0`, image `ghcr.io/jeremiahm37/librarr:v1.5.0` (digest `sha256:adab7505c58dcbc536f66b23bf30cd02e3bd4abf8ae10875ab793c8b6536bfaf`)
- **Lane:** `L2-L3 local` — manifests, schema and namespace gates only; no live cluster, CNP datapath or ESO proof in this lane.
- **Phase:** `post-exec full` — 2026-11-24. Local deterministic gates were executed after implementation; live cluster, DNS, ESO, hardlink and Longhorn rows stay explicitly deferred post-merge.

Local, deterministic gates are the evidence for this slice. There is no live
cluster, no secret read, no commit, no push and no provider/VPN change. The
workload has no unit-test runner in this repo, so the ordinary structural
gates below substitute for behavior-level RED/GREEN: before implementation
`kustomize build apps/media/librarr/base` exited 1 (path absent), which is the
observed RED; after implementation the same command must exit 0 (GREEN).

## W-row matrix

| ID | Check | Interface | Expected | Owner | State |
| --- | --- | --- | --- | --- | --- |
| W1 | Workload manifests render | `kustomize build apps/media/librarr/base` | exit 0, HelmRelease + CNP + HTTPRoute + ConfigMap-bearing values | agent, local | local PASS |
| W2 | Standalone production overlay renders | `kustomize build apps/media/librarr/production` | exit 0, base + Longhorn RecurringJobs, no duplicate IDs | agent, local | local PASS |
| W3 | Family overlay wiring | `kustomize build apps/media/production` | exit 0, librarr base and `librarr/base/storage` each listed once | agent, local | local PASS |
| W4 | Schema validation | `scripts/validate-kubeconform.sh apps/media/librarr apps/media/production` | PASS, 0 invalid | agent, local | local PASS |
| W5 | app-template values render against chart 5.3.0 | `helm template` with the HelmRelease `spec.values` and the cached 5.3.0 chart | exit 0, ConfigMap + PVC + Service + Deployment rendered | agent, local | local PASS (schema keys reviewed manually; no standalone JSON-Schema validator in the toolchain) |
| W6 | Diff hygiene | `git diff --check` | exit 0, no whitespace error | agent, local | local PASS |
| W7 | Banned literals absent from authored files | hidden-aware grep over `apps/media/librarr`, `docs/research/librarr-integration.md`, `odd/librarr-books-engine` | 0 matches in authored files | agent, local | local PASS |
| W8 | No secret material in files | inspect authored diff for literal credentials/tokens | 0 values; only Secret names, keys and refs | agent, local | local PASS |
| W9 | CNP preflight | `cilium preflight validate-cnp` / `cilium-dbg preflight validate-cnp` | tool present and clean | agent, local | unavailable (see results) |
| L1 | ESO targets Ready in `media` | `kubectl -n media get externalsecret` | `prowlarr-secrets` and `qbittorrent-secrets` Ready; values never printed | human, live | deferred post-merge |
| L2 | Route resolves internally | DNS lookup of `librarr.athanor.local` | internal gateway VIP; Blocky customDNS mapping now in git, live resolution still unproven | human, live | git mapping added; live deferred post-merge |
| L3 | Reciprocal qBit CNP lane | `apps/media/qbittorrent/base/networking/cnp.yaml` | explicit `librarr → :8080` ingress lane, namespace-prefixed | agent, git | local PASS; live datapath deferred |
| L4 | Datapath verdict | Hubble from Librarr to Prowlarr/qBit on 9696/8080 | `EGRESS ALLOWED`, `INGRESS ALLOWED`, `FORWARDED` | human, live | deferred post-merge |
| L5 | Hardlink contract | in-pod link across `/data/torrents/complete` → `/data/media/books`, compare `stat -c '%d %i'` | same device and inode, no EXDEV | human, live | deferred post-merge |
| L6 | Backup membership | Longhorn Volume label + RecurringJob history | group `librarr` job fires; label applied imperatively | human, live | deferred post-merge |
| L7 | Writer/reader split | Komga mount + Librarr mount | Komga RO subPath, Librarr whole-claim RW; no second writer | human, live | deferred post-merge |

## Registry-specific assertions

- `LIBRARR_SOURCES_PATH` is set to the mounted file; `LIBRARR_SOURCES_URL`
  is deliberately absent so no remote/default/cache fallback can win.
- The registry JSON declares exactly one driver key (`prowlarr`) and the
  protocols `torznab` and `newznab`; no other source driver key is present.
- No CSV import route, no direct-source driver and no metadata-writer
  authority is enabled. The reader decision remains Komga.
- All credentials arrive through `secretKeyRef` to pre-existing ESO targets;
  no value, URL query key or token appears in any authored file.

## Approved follow-up (same worktree, no commit/push/live cluster)

The parent approved these five additional paths after Option A. All edits are
in git only; nothing was applied to a cluster.

| Path | Follow-up edit |
| --- | --- |
| `apps/media/qbittorrent/base/networking/cnp.yaml` | Added rule 5: `librarr` ingress on 8080 with `k8s:io.kubernetes.pod.namespace: media` + `app.kubernetes.io/name: librarr`, mirroring the mylar3 lane. This is the reciprocal half of librarr's egress rule 2; both ends now name the same identity and port. |
| `infrastructure/controllers/extended/networking/blocky/base/config.yaml` | Added explicit `librarr.athanor.local: 192.168.100.241` customDNS mapping (internal gateway VIP, explicit-over-wildcard, same shape as the other internal routes). |
| `apps/media/librarr/base/networking/route-http.yaml` | Comment only: removed the stale "separate edit surface / name does not resolve" caveat and replaced it with a pointer to the Blocky mapping. |
| `docs/research/INDEX.md` | Added the `librarr-integration` row under `## Other research`, dated 2026-11-24. |
| `odd/librarr-books-engine/testing-plan.md` | This section plus refreshed row states and re-run gate results below. |

L2 and L3 are therefore no longer git blockers; only their live attestations
remain. No secret material, provider/VPN change, namespace or PSS change was
made in the follow-up.

## Local gate results

Run from `/home/aner/workspaces/homelab.feat-librarr-books-engine`, with the
mise-pinned toolchain on PATH. Results are filled from the authoring run; a
future runner must re-run the exact commands rather than trust this table.

| Command | Result |
| --- | --- |
| `kustomize build apps/media/librarr/base >/dev/null` | RED before files: exit 1; GREEN after: exit 0 |
| `kustomize build apps/media/librarr/production >/dev/null` | exit 0 |
| `kustomize build apps/media/production >/dev/null` | exit 0 |
| `scripts/validate-kubeconform.sh apps/media/librarr apps/media/production` | PASS — 5 overlays rendered, 129 resources, 0 invalid, 0 errors, 0 skipped; exit 0 |
| `helm template librarr "$HOME/.cache/helm/repository/app-template-5.3.0.tgz" -f <extracted spec.values>` | exit 0; rendered ServiceAccount, ConfigMap (`sources.json`), PVC, Service, Deployment with both probes and all three secretKeyRefs |
| `git diff --check` | exit 0 |
| `rg --hidden -n -i '<banned-source-pattern>' apps/media/librarr docs/research/librarr-integration.md odd/librarr-books-engine` | exit 1 (no matches) after one draft phrase was corrected |
| `cilium preflight validate-cnp --help` | exit 1 — `unknown command "preflight" for "cilium"`; `cilium-dbg` not installed, so CNP preflight is unavailable locally |
| `bash scripts/check-namespaces.sh` | PASS — 42 namespaces, zone enum / capability allowlist / selector cross-reference / canonical forms / `k8s:` prefix all OK; exit 0 |
| `rg --pcre2 -n '(?<!k8s:)io\.kubernetes\.pod\.namespace' apps/media/librarr` | exit 1 (no matches) |

Follow-up re-run after the five approved edits:

| Command | Result |
| --- | --- |
| `kustomize build apps/media/librarr/base >/dev/null` | exit 0 |
| `kustomize build apps/media/librarr/production >/dev/null` | exit 0 |
| `kustomize build apps/media/production >/dev/null` | exit 0 (includes the new qBit CNP lane) |
| `kustomize build infrastructure/controllers/extended/networking/blocky/base >/dev/null` | exit 0 |
| `scripts/validate-kubeconform.sh apps/media/librarr apps/media/production infrastructure/controllers/extended/networking/blocky` | PASS — 8 overlays rendered, 148 resources, Valid 145 / Invalid 0 / Errors 0 / Skipped 3, exit 0; the 3 skips are schema-coverage gaps in the added Blocky scope, not invalid resources |
| `bash scripts/check-namespaces.sh` | PASS — 42 namespaces, all five checks OK, exit 0 |
| `rg --hidden -n -i '<banned-source-pattern>' apps/media/librarr docs/research/librarr-integration.md odd/librarr-books-engine apps/media/qbittorrent/base/networking/cnp.yaml infrastructure/controllers/extended/networking/blocky/base/config.yaml docs/research/INDEX.md` | exit 1 (no matches) |
| `rg -n -A5 'app.kubernetes.io/name: "librarr"' apps/media/qbittorrent/base/networking/cnp.yaml apps/media/librarr/base/networking/cnp.yaml` | exit 0; qBit line 99 has the 8080 port rule and librarr line 19 is the endpointSelector identity — both ends symmetric |
| `rg --pcre2 -n '(?<!k8s:)io\.kubernetes\.pod\.namespace' apps/media/librarr/base/networking/cnp.yaml apps/media/qbittorrent/base/networking/cnp.yaml` | exit 1 (no matches) |
| `cilium preflight validate-cnp --help` | exit 1 — `unknown command "preflight" for "cilium"`; `cilium-dbg` still absent, so CNP preflight remains unavailable locally |
| `git diff --check` | exit 0 |

Schema caveat: a negative control with `invalidTopLevelKey: true` also made
`helm template` and `helm lint` exit 0, so those commands prove rendering,
not schema enforcement. Every values key used here was checked against
`infrastructure/controllers/core/system/app-template/base/values.schema.json`;
no standalone JSON-Schema validator is installed in this worktree.

## PRESERVE

The family overlay is shared with every media workload. W3 proves that adding
librarr did not change the rendered output of sibling workloads beyond the
two intended new resources; W4 applies the same schema gate to the whole
family. No existing command, option or parser was changed, so there is no
differential behavior check to run.

## REFACTOR

No refactor was needed. The manifest follows the chaptarr/mylar3 envelopes
and the Longhorn storage skill's per-app RecurringJob mold; deviations are
recorded in `apps/media/librarr/base/README.md` rather than smuggled into
shared code.
