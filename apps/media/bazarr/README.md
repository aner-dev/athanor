# Bazarr — subtitle sidecar (arr-stack S3)

Subtitle companion for the arr-stack: it watches what Radarr (and, in phase 2,
Sonarr) has imported, fetches the missing subtitle from the providers you
enabled, and writes it as a **sidecar file next to the video** so the L4 reader
picks it up with no rescan of the library graph.

It is a **writer, but a deliberately narrow one** — see "Writer scope". Radarr
stays the only writer of the video files themselves
(`docs/guides/arr-stack-topology.md`).

- ODD: `odd/tasks/cine-harness-phase1.md` T3 (S3), paper `odd/tasks/cine-harness.md`.
- Standards: `docs/guides/arr-stack-standards.md` (L3a manager lane),
  `docs/guides/arr-stack-topology.md` (layout + mount contract).
- Mold: `apps/media/radarr` (LSIO manager shape), `apps/media/jellyfin` (subPath
  claim handling, one persistence entry with N mounts).

## Shape

| Piece | Value | Why |
|---|---|---|
| Vehicle | bjw-s `app-template` 5.3.0 via shared OCI pin | ADR-113: no upstream chart exists |
| Image | `lscr.io/linuxserver/bazarr:v1.6.2-ls373` + digest | highest stable tag read from the registry (`crane ls`, 2026-11-18); `development-*`/`*beta*` tags are a one-way DB migration, never used |
| Identity | pod `568:568`, `fsGroup 568`, `OnRootMismatch`; container root + `SETUID/SETGID` | LSIO s6 preinit must start as root; the pod-level 568 is what the *files* are owned by |
| Strategy | `Recreate` | RWO `/config` sqlite + shared RWO `qbittorrent-data` claim; a surge pod cannot attach either |
| `/config` | `longhorn-strict-local` 2Gi, `keep`, group `bazarr` | `config.yaml` (profiles, providers, path mappings) + `db.sqlite3` (history, blacklist) |
| Media | `media/movies` + `media/tv`, **one** claim entry, two `subPath` mounts, **read-write** | the sidecar must land beside the video; the mount is scoped to those two subtrees and nothing else |
| Probes | `GET /` on 6767 | LSIO serves the WebUI at `/`; any 2xx/3xx is healthy, so auth is never a probe dependency |
| Exposure | `bazarr.athanor.local` → `internal-gateway` `websecure` | family service, Tailnet/LAN only (website-exposure.md). No external route, ever |
| Egress | `radarr:7878`, `subf2m.co`, `www.subs4free.info`, `images.subs4free.info`, `www.subs4series.com`, `api.github.com` | enumerated with source evidence in `networking/cnp.yaml`; DNS inherited |
| Metrics | none | Bazarr ships no `/metrics`; see Observability |

## Writer scope (S3) — what "sidecar only" means, exactly

Bazarr may create **one new kind of file** in the library: the subtitle
(`*.srt`, `*.ass`) that sits next to a video file. It never rewrites, renames or
moves the video, and it never touches the download plane.

The mount makes the scope real:
`/data/media/movies` and `/data/media/tv` are mounted through `subPath`, so
`/data/torrents/`, `media/music`, `media/comics`, `media/manga` and
`media/youtube` **do not exist** inside Bazarr's filesystem. That is the
mount-isolation rule from `arr-stack-topology.md` (§4): the enforcement is the
mount, not a setting.

**The limit, recorded rather than glossed:** POSIX cannot grant write on
`*.srt` and deny write on `*.mkv` inside the same directory, so the mount is
read-write at the *subtree* level. The extension-level guarantee is Bazarr's
behaviour plus the policy that **nothing else is allowed to write `media/`
video**: Radarr is the sole video writer, Jellyfin is mounted `readOnly`, and
any third writer is a topology violation. If a future slice needs a hard
filesystem guarantee, the options are a dedicated `media/subtitles` tree with
symlinks the reader follows, or an ACL-managed mount — both are topology
changes, not a one-line edit here.

Corollary for agents: **never** `cp`/`mv`/`rsync` video files from a shell
mounted into this pod, and never "fix" a subtitle by editing files through
Bazarr's mount by hand. Bazarr's DB tracks what it downloaded; a hand-placed
`.srt` is invisible to it and will be re-downloaded or blacklisted.

## "Triggered by the managers, never a solo scan" (S3)

Bazarr's sources are the managers, configured in the UI (`Settings → Sonarr` /
`Settings → Radarr`) with each manager's API key and URL. What *should* have a
subtitle is therefore the manager's decision (its wanted list), and Bazarr never
invents a title, never scans the filesystem for "unmanaged" media, and holds no
library graph of its own.

Consequences to keep:

1. **Radarr first.** With no manager configured, Bazarr has nothing to do —
   an empty wanted list is the correct, honest state, not a broken install.
2. **Path identity, not path mapping.** The container mounts the library at the
   same absolute paths Radarr uses (`/data/media/movies`, `/data/media/tv`), so
   the mapping in the UI is the identity (`/data/media/movies` ↔
   `/data/media/movies`). A divergent mount root here would need Bazarr's
   dumb-search/replace `Path Mappings`, which is exactly the drift
   `arr-stack-standards.md` L3a warns about — if it looks necessary, the mount
   roots diverged.
3. **One writer per subtree still holds.** "Bazarr writes `media/tv`" does not
   make it a second writer of TV: Sonarr moves/renames video, Bazarr adds
   sidecars beside it. They never rewrite the same file.

## Providers (declared, credential-free)

Three providers, all free and account-less, chosen for the bilingual (ES + EN)
target of S3 — the subtitle pair is the *only* learning lever this harness wires
into the PKM, so the ES and EN halves have to come from sources that work with
no account:

| Provider | Hosts (in CNP) | Half | Evidence |
|---|---|---|---|
| `subf2m` | `subf2m.co` | EN (multilingual catalogue) | `custom_libs/subliminal_patch/providers/subf2m.py:54` |
| `subs4free` | `www.subs4free.info`, `images.subs4free.info` | ES | `…/subs4free.py:76,79` (the `images.` host is its anti-block probe; the provider refuses to run when it is unreachable) |
| `subs4series` | `www.subs4series.com` | ES (series-first) | `…/subs4series.py:77` |

Bazarr master source read 2026-11-18; every host above is a literal in that
code, not an inferred domain. Enable them in the UI (`Settings → Providers`) —
the CNP already admits exactly this set and nothing wider.

**Not declared, and why** (each is a lane in `networking/cnp.yaml` the day it is
turned on, never a world rule):

- `opensubtitlescom` — the real workhorse, but downloads need an account (and
  VIP for quota) and its base URL is resolved from the login response, so it can
  only enter together with a credential contract record (below).
- `subdl`, `subsource` — free tiers, but each needs an API key.
- `gestdown` (ADDIC7ED proxy) — ADDIC7ED is in Bazarr's own
  `PROVIDERS_FORCED_OFF` (`bazarr/app/get_providers.py`), so no English-only
  provider beyond `subf2m` is declared here.
- Machine translation / WhisperAI — a local Whisper endpoint would be a new
  workload in this namespace (GPU/CPU cost, own slice), never a URL in this CNP.

## Pending wiring — NOT in this slice

### 1. Reciprocal CNP half in Radarr (parent-owned)

Bazarr's egress lane to `media/radarr:7878` exists (lane 1 of
`base/networking/cnp.yaml`). Radarr's policy does **not** admit it yet:
`apps/media/radarr/base/networking/cnp.yaml` lane 3 is an explicit
`# Bazarr (T3) will need a lane here when it lands` placeholder. Cilium admits a
connection only when *both* ends allow it, so until that lane lands every Bazarr
→ Radarr call reads `POLICY_DENIED` against a healthy pod (it surfaces as a
timeout, not a refusal — soularr precedent).

The edit belongs to the file's owner (it is outside this slice's edit surface):

```yaml
    - fromEndpoints:
        - matchLabels:
            k8s:io.kubernetes.pod.namespace: "media"
            app.kubernetes.io/name: "bazarr"
      toPorts:
        - ports:
            - port: "7878"
              protocol: TCP
```

### 2. Aggregator entry (parent-owned)

`apps/media/production/kustomization.yaml` does not list Bazarr. That entry *is*
the production-adoption decision (`kustomize-overlays.md` §4/§6):

```yaml
  - ../bazarr/base
  - ../bazarr/base/storage
```

Prune-aware (§6 rule 4): uncommenting deploys; removing later deletes the
HelmRelease/HTTPRoute/ReferenceGrant/CNP — the `/config` claim survives only via
`helm.sh/resource-policy: keep`. Never list `../bazarr/production` next to
`../bazarr/base/storage`: both would emit the same RecurringJob IDs.

### 3. API-key contracts (T3-followup with bao)

**Nothing is hardcoded, and nothing is guessed.** Fase 1 configures the managers
in the UI; the contract records land afterwards, in *one* change per key that
covers both sides (the payload gate checks both directions — a manifest without a
record reports `missing-manifest`, a record without a manifest
`unknown-manifest`; `docs/conventions/external-secrets-contract.md`, ADR-088):

| Purpose | Contract record (proposed) | Property | Consumers |
|---|---|---|---|
| Radarr API key, one source of truth | `k8s/media/radarr` | `api_key` | Radarr `RADARR__AUTH__APIKEY` + Bazarr `RADARR_API_KEY` |
| Sonarr API key (phase 2, when Sonarr lands) | `k8s/media/sonarr` | `api_key` | Sonarr `SONARR__AUTH__APIKEY` + Bazarr `SONARR_API_KEY` |
| Bazarr's own API key | `k8s/media/bazarr` | `api_key` | nothing yet — first consumer is a future automation, not Fase 1 |
| Account-based provider (opensubtitles.com / subdl / subsource), if adopted | — | — | open question: provider credentials may not belong in OpenBao at all (they are per-account, human-owned); decide in the same slice that enables the provider |

Ordering is load-bearing: the record must be converged **before** the manifest
references it, or the pod parks in `CreateContainerConfigError` while an honest
"manager not configured yet" would have been recoverable in the UI. That is why
this slice wires no `secretKeyRef` and no `ExternalSecret` at all. Which
mechanism injects Bazarr's keys is also unverified (Bazarr reads providers and
managers from `/config/config/config.yaml`, which is MATERIAL — never read,
never printed; an env-override shape has not been measured), so the followup
measures it before pinning anything.

### 4. Sonarr (phase 2)

`media/tv` is mounted and the CNP declares the ES series provider, but Sonarr
does not exist yet (`arr-stack-standards.md` L3a: "Sonarr fase 2"). When it
lands it needs: its own HelmRelease/CNP, an ingress lane for
`app.kubernetes.io/name: bazarr` **and** a Sonarr egress lane here on `8989`.
No lane is opened for it now: a policy entry for a workload that does not exist
admits nothing and hides the missing reciprocal half.

## Operator steps (UI state, not manifest state)

Everything below lives in `/config/config/config.yaml` (or its sqlite), so a
manifest cannot express it without an app-side config-as-code vehicle:

1. **Languages.** Profile: `English` + `Spanish` (both enabled; a "bilingual
   pair" is what the PKM lever needs — one `.srt` per language, or the release's
   own multi-language file when it carries both).
2. **Radarr source.** `Settings → Radarr`: URL `http://radarr.media.svc.cluster.local:7878`
   (or `http://radarr:7878`), API key from the Radarr UI while the contract
   record does not exist, path mapping `/data/media/movies` ↔
   `/data/media/movies` (identity).
3. **Sonarr source.** Not configured in Fase 1 — the API endpoint is dead until
   the phase-2 workload lands, and a configured-but-dead source only produces
   error noise.
4. **Providers.** Enable exactly `subf2m`, `subs4free`, `subs4series` (the CNP
   set). Any other provider fails closed on egress — deliberately, so the policy
   and the setting stay one commit apart.
5. **Automatic search.** Enable "automatic subtitle downloading" for movies;
   keep the *Hi/forced* flags per taste, and do **not** enable a periodic "scan
   my filesystem for new media" mode — the wanted list comes from the managers
   (see above).
6. **Don't** enable the in-app updater: the image pin is the only update path
   (ADR-015), and `objects.githubusercontent.com` is not open on purpose.

## Precondition (blocks the deploy, not the PR)

`media/movies` (created by Radarr's `init-media-movies`) and `media/tv` must
exist **inside** the `qbittorrent-data` claim, owned `568:568`, **before** the
first start.

- `media/tv` has no writer yet (Sonarr is phase 2) — same T0 human/ops seeding
  step Jellyfin documents. A missing dir is created `root:root` by the kubelet
  for the subPath bind, and Bazarr (uid 568) then fails to write a sidecar
  there. The pod still starts; only TV subtitles fail, which is why this is a
  precondition and not a blocker for the PR.
- Bazarr must **not** create or chown library dirs: seeding is the producer's
  job (this is why there is no `initContainers` block here, unlike Radarr).

## Storage and backup

`/config` is a chart-managed 2Gi PVC on `longhorn-strict-local` (sqlite belongs
on strict-local, never on the media class), kept across `helm uninstall` by
`helm.sh/resource-policy: keep`, and enrolled in the `bazarr` Longhorn
RecurringJob group (daily snapshot retain 7; weekly S3 backup retain 4). Volume
label membership must be verified after the first reconcile (Longhorn does not
copy the PVC label onto the Volume — measured 2026-11-13).

**OPEN (never silent):** same question as navidrome/komga/jellyfin — a volume
snapshot of a running sqlite (WAL) volume restores consistently through Longhorn
but is not a portable logical dump. Losing Bazarr's DB costs a re-search, so
this stays a follow-up, not a blocker.

## Observability: metrics absence declared

Bazarr exposes **no** `/metrics` endpoint. Per the family rule the absence is
declared instead of faked: no `VMServiceScrape`/`VMPodScrape`, no
`athanor.io/probe: blackbox` on its Service. What you can observe: pod
liveness/readiness on `/`, container logs, and the per-provider throttle state
in the UI (Bazarr's own `provider_throttle_map`). The `media` namespace already
carries `athanor.io/metrics-scrape: "true"` for its siblings; that label admits
vmagent into the namespace and collects nothing from Bazarr until a scrape
object exists here.

## Validation status (pre-merge, honest)

- Rendered and schema-validated locally: `kustomize build` on `base/` and
  `production/`, `scripts/validate-kustomize.sh`, `scripts/validate-kubeconform.sh`.
- **Not** rolled out: no k3d lane was run for this slice. The S4 validation
  (create → Flux → CNP preflight → SOPS → destroy) is T4's and needs the branch
  pushed for the ephemeral Flux `GitRepository` to reconcile it; nothing was
  pushed here. So `readOnlyRootFilesystem: false`, the s6 identity shape and the
  sidecar write path are proven by precedent (qbittorrent/radarr live) and by
  the image config (`/init` entrypoint, no `User:`, `/config` volume), not by a
  run of this exact pod.
