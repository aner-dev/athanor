# Jellyfin — video lane, L4 reader (`media` namespace)

Self-hosted media server for the homelab video library: one web UI plus native
clients (Roku, Android, desktop) over the LAN and the Tailnet. It is the L4
**reader** of the arr-stack: it renders the library, it never writes it.

- ODD: `odd/tasks/cine-harness-phase1.md` T2 (S2), paper `odd/tasks/cine-harness.md`.
- Standards: `docs/guides/arr-stack-standards.md` (L4), `docs/guides/arr-stack-topology.md`
  (path layout + mount contract), `docs/guides/cine-playback-human-guide.md` (operator use).

## Shape

| Piece | Value | Why |
|---|---|---|
| Vehicle | bjw-s `app-template` 5.3.0 via shared OCI pin | ADR-113: no upstream chart exists |
| Image | `jellyfin/jellyfin:2026111613` + index digest | official image, no `User:` and no root preinit, so pod-level 568 is the whole identity contract; tags are date-stamped (`crane ls`, read 2026-11-18) and the pin is by digest |
| Identity | `568:568`, `fsGroup 568`, `runAsNonRoot`, `drop ALL` | shared media group (L0); the image runs as the user it is given |
| Strategy | `Recreate` | RWO `/config` sqlite + shared RWO `qbittorrent-data` claim |
| `/config` | `longhorn-strict-local` 5Gi, `keep`, group `jellyfin` | `data/jellyfin.db` holds libraries, users, API keys, resume points and played state — NOT derivable from the files |
| `/cache` | `emptyDir`, `sizeLimit: 10Gi` | transcodes, trickplay tiles and the image cache are 100% regenerable; the only volume a transcode storm can grow |
| Libraries | `media/movies` + `media/tv` + `media/youtube`, **one** claim entry, three `subPath` mounts, `readOnly: true` | mount isolation is the enforcement (`arr-stack-topology.md`): the reader cannot write NFO, artwork or subtitles because the mount is read-only |
| Probes | `GET /health` on 8096 | anonymous, answers as soon as the HTTP server is up (the image itself declares `HEALTHCHECK_URL=.../health`) |
| Provisioning | seed `system.xml` ConfigMap + suspended `jellyfin-reconcile` Job | wizard, library/user/API-key state and browser branding (SSO login button) are manifest state, reconciled through the API — see Provisioning below |
| Exposure | `jellyfin.athanor.local` → `internal-gateway` listeners `http:80` **and** `websecure:443` | Roku cannot validate the private CA (standards L4: `http://…`, never https); browsers get TLS. No `external-gateway` parent, ever |
| Egress | `api.themoviedb.org` + `image.tmdb.org` on 443 | Jellyfin's own metadata/image plane, enumerated with source evidence in `networking/cnp.yaml` |
| Metrics | none | Jellyfin ships no `/metrics`; see Observability |

## Mount contract (why three subPaths and one claim entry)

Jellyfin is a **consumer**: `docs/guides/arr-stack-topology.md` gives it
`media/movies` + `media/tv` + `media/youtube` through `subPath`, `readOnly: true`,
on the single `qbittorrent-data` claim. Three consequences worth knowing:

1. **One persistence entry, N subPath mounts.** Two entries pointing at the same
   PVC wedged volume setup with `failed to process volumes=[…]: context deadline
   exceeded` (2026-11-17 incident,
   `docs/til/2026-11-17-komga-double-volume-entry.md`). Never split this entry.
2. **Read-only is the whole "never writes NFO" rule.** There is no Jellyfin
   setting to trust: the library tree is mounted `ro`, so a metadata saver that
   tries to write NFO or artwork fails at the filesystem. Fix wrong
   metadata/subtitles in Radarr (NFO) or Bazarr (`.srt`), never "in Jellyfin".
3. **`youtube/` is a separate library, never merged with `movies/`.** The
   topology marks it ACTIVA (2026-11-18) with a different preset and a different
   identity: mixing it into the movies library muddies the Cine Harness P0
   identity (`docs/research/cine-harness-decision.md`).

## Precondition (blocks the deploy, not the PR)

`media/movies`, `media/tv` and `media/youtube` must exist **inside** the
`qbittorrent-data` claim, owned `568:568`, **before** the first start.

- `media/movies` is created by Radarr's writer-side `init-media-movies`.
- `media/tv` (Sonarr is phase 2) and `media/youtube` (Fase 0) have no writer yet:
  qBit's `init-data-dirs` creates only `torrents/{incomplete,complete}` and
  `media`.
- A missing dir is created `root:root` by the kubelet for the subPath bind and
  Jellyfin registers an empty library. Seeding/chown is a human/ops step (T0),
  never an init container here: writing into the library is the producer's job.

## Provisioning (declarative: seed XML + API reconcile)

Odd task: `odd/tasks/jellyfin-provisioning.md` T1/T2 (S1-S3). The wizard, the
library list and the admin account are **manifest state**, in two layers:

| Layer | Artifact | What it owns |
|---|---|---|
| Seed | `base/provisioning/system.xml` → ConfigMap `jellyfin-system-seed` → `seed-system-xml` init container (`cp -n` into `/config/config/system.xml`) | the wizard's first screen: `ServerName`, `UICulture`, `MetadataCountryCode`, `PreferredMetadataLanguage` |
| Reconcile | `base/provisioning/reconcile-jellyfin.py` → ConfigMap `jellyfin-provisioning` → suspended CronJob `jellyfin-reconcile` | the admin user + wizard completion, the three libraries, the `athanor-provisioner` API key, `/System/Configuration`, the login-button branding (`/System/Configuration/branding`), the admin policy and the admin playback preferences |

Why two layers, and why neither alone is enough:

- **The seed only lands before the first start.** `system.xml` is read at
  startup and rewritten by every config save, so `cp -n` (never a read-only
  bind: that breaks the server's own first save) pins the wizard defaults in
  git and then gets out of the way.
- **Libraries, users, policies and API keys are database state**
  (`/config/data/jellyfin.db`) with no environment knob and no XML surface.
  The API is the only declarative path (S3), and it is a mutating one.

Every reconcile step is **read-then-write**: `GET`, diff against the desired
state at the top of the script, `POST` only on a difference — and
`/System/Configuration`, `/System/Configuration/branding` and `/Users/{id}/Policy`
**replace the whole document**, so what is posted is the document that was
just read with the desired keys merged in. A UI edit made a minute earlier is
never reverted by a stale copy. Nothing is ever deleted: drift the script
cannot repair (a library registered on a different path, a credential that
does not match the database) is reported and the Job exits non-zero — that is
a human decision.

**Branding is declarative too (Jellyfin 13).** The SSO-Auth plugin registers
the provider but renders no login button: upstream's "Creating A Login Button
On The Main Page" requires a form in the branding `LoginDisclaimer` plus a
CSS rule, so both live in `DESIRED_BRANDING` in the reconcile script. Jellyfin
13 serves them from the **lowercase** named config
`/System/Configuration/branding` — not `/System/Configuration`, and not the
capitalised `/System/Configuration/Branding` (a different, splashscreen-only
document). The form action is relative (`/sso/OID/start/authelia`): no public
host is baked into the manifest.

### Operator steps

1. **Provide the credential (contract applied, ESO-projected).** The Job reads
   Secret `jellyfin-admin`, key `admin_password`. The contract payload
   `k8s/media/jellyfin` (property `admin_password`, generator
   `human-ceremony` — it is the password a human types into the login form, so
   it is never broker-generated) is converged, and
   `base/security/external-secret.yaml` projects it via ESO. Break-glass
   only, create the Secret by hand in the same form:
   `kubectl -n media create secret generic jellyfin-admin --from-literal=admin_password='<the value you will type into Jellyfin>'`,
   and record it where the humans keep credentials (never in git, never in a
   transcript). Whatever the ceremony or an interim Secret supplies becomes
   the admin password for the life of the account: the reconcile Job creates
   the user on the first run and never resets an existing one.
2. **Let the pod start once** (`Flux` → Deployment → `/health` green). The
   init container logs `seed: /config/config/system.xml present`; the server
   answers `StartupWizardCompleted: false`, i.e. it is waiting for the Job.
3. **Run the reconcile on demand** — the CronJob is `suspend: true` with a
   never-firing schedule (`0 0 31 2 *`), so nothing happens by timer:

   ```sh
   kubectl -n media create job --from=cronjob/jellyfin-reconcile jellyfin-reconcile
   kubectl -n media logs -f job/jellyfin-reconcile
   ```

   Expected lines, in order: `health: 200`, `startup: admin user 'admin'
   created`, `startup: wizard completed`, `auth: authenticated user=admin …
   token=present`, `libraries: Movies/Shows/YouTube: created …`,
   `api-key: present app=athanor-provisioner (value never logged)`,
   `system: in sync …`, `branding: in sync …`, `policy: in sync …`,
   `prefs: …`, `done: reconciled`. On the first run after this slice lands,
   `branding: applied ['CustomCss', 'LoginDisclaimer']` is expected instead.
   A second run is the idempotency check: every layer reports `in sync` and
   the only `POST` in the log is the authentication call.
4. **Read the diff before writing, if you want to.** `JELLYFIN_RECONCILE_DRY_RUN`
   ships as `"0"`; set it to `"1"` in
   `base/provisioning/cronjob-reconcile.yaml`, let Flux reconcile, run the Job
   as in step 3, read the `dry-run: would POST …` lines, then set it back — the
   flag is a reviewed manifest edit on purpose, so a dry run can never be
   mistaken for a real one.
5. **Browser proof of SSO (the button, not just the provider).** After the
   reconcile reports `branding: applied …` (or `branding: in sync` on later
   runs), open `https://jellyfin.athanor.local` in a logged-out/private window
   and hard-refresh: the login card must show **Sign in with SSO** below the
   User/Password fields. Clicking it must redirect to Authelia and return with
   a session. That visible button is the proof — `GET /SSO/OID/GetNames`
   returning `["authelia"]` only proves the plugin sees a provider; the plugin
   never draws the button itself. Do not paste the form into Dashboard →
   Branding by hand: the script owns it. Roku keeps the local password path.
6. **Still UI-side, deliberately:** leave metadata savers that WRITE
   disabled/unchecked where the UI offers them (the read-only mount already
   forbids writing; a UI that appears to allow it only produces failed-task
   noise), and do **not** enable a periodic "scan + remove missing items" while
   Radarr is moving files — Jellyfin deletes items whose files vanished
   mid-move, and with them the watch state that feeds the vault stub. Scan on
   demand until the writer lane is quiet.

### Interpretation recorded (never silent)

- **"TV Show by Date" is a layout, not a collection type.** The YouTube
  library is created with `collectionType=tvshows`; the per-show/date shape
  comes from the ytdl-sub directory layout
  (`tv_shows/<show>/Season <yyyy>/…`, `docs/research/cine-harness-decision.md`
  §A). Jellyfin has no `tvshows-by-date` collection type.
- **The API shapes carry a runtime fallback.** Library creation is sent in the
  current shape (`AddVirtualFolderDto.LibraryOptions.PathInfos`); on a 400/404/
  415 the script retries the 10.8 shape (`paths` as a query parameter) and the
  log line names which one the server accepted. Same for the user-preferences
  pair (`GET /Users/{id}` → `POST /Users/{id}/Configuration`). Proven by the
  podman lane 2026-11-29 vs pinned `2026111613` (server 13.0.0): the current
  `libraryOptions` shape is accepted, the 10.8 fallback never fired (S4).

## Adoption (live via the family aggregator)

The manifests build and are complete; the family aggregator already deploys
them — `apps/media/production/kustomization.yaml` carries both lines
(`../jellyfin/base` + `../jellyfin/base/storage`). The standalone
`production/` overlay in this directory is *not* wired to any orchestrator
and stays that way (wiring both would emit duplicate RecurringJob IDs).

```yaml
  - ../jellyfin/base
  - ../jellyfin/base/storage
```

Prune-aware (`kustomize-overlays.md` §6 rule 4): uncommenting deploys,
removing later deletes the HelmRelease/Route/ReferenceGrant/CNP — the `/config`
claim survives only because it carries `helm.sh/resource-policy: keep`.

## Secrets

**The image needs none** (it bundles its own TMDb API key), but the reconcile
Job consumes one credential:

| Secret | Key | Consumer | Status |
|---|---|---|---|
| `jellyfin-admin` | `admin_password` | `jellyfin-reconcile` Job only (mounted `optional: true`; the script exits 2 naming the missing property) | **live** — payload `k8s/media/jellyfin` converged; `base/security/external-secret.yaml` projects it (ESO on a missing path would create an *empty* Secret, so a missing property fails closed via the `optional:true` + exit-2 path) |

The admin password is stored as a hash in `jellyfin.db`; the Job is the only
workload that reads the plaintext, and its log never prints it. The
`athanor-provisioner` API key the Job registers on the server is likewise never
logged — its first real consumer (the phase-2 watch-state exporter) reads it
under that slice's own contract record. Both projections live in
`base/security/` (`jellyfin-admin` + `jellyfin-secrets`, the latter carrying
the SSO `client_secret`).

## Backups

`/config` only: Longhorn daily snapshot + weekly S3 backup for the `jellyfin`
group, plus `helm.sh/resource-policy: keep` on the claim. `/cache` is an
`emptyDir` and is deliberately not covered. The media tree belongs to the
`qbittorrent-data` claim's own lane.

**OPEN (never silent):** the same question navidrome and komga leave open — a
volume snapshot of a running sqlite (WAL) volume restores consistently through
Longhorn but is not a portable logical dump. Jellyfin has no scheduled sqlite
backup of its own. A portable dump into the `athanor-vault` RustFS lane stays a
follow-up until the harness needs to prove the watch state survives a rebuild.

## Observability

**Sin métricas por diseño.** The server exposes no Prometheus endpoint without
the OpenTelemetry plugin (not installed, and installing a plugin opens
`repo.jellyfin.org` egress — a new authorization). So: no `/metrics` expected,
no `VMServiceScrape`, no `athanor.io/metrics-scrape` label on the Service, no
dedicated blackbox probe. Readiness/liveness go to `GET /health` on 8096 and the
Gateway is the only L7 health signal.

## CNP

Two policies, one endpoint selector each:

- **The server** (`networking/cnp.yaml`): ingress on 8096 from the reserved
  `ingress` entity (both listeners terminate at the Gateway, so Roku over `:80`
  and browsers over `:443` arrive with the same identity — not with cilium-envoy
  pod labels, which never match because Envoy is hostNetwork) and from any
  endpoint in `media` (the seam the reconcile Job already uses, plus the phase-2
  watch-state exporter). Egress is enumerated to the TMDb API and the TMDb image
  CDN with source evidence; DNS is inherited from the cluster-wide CCNP and
  never duplicated here.
- **The reconcile Job** (`provisioning/cnp-reconcile.yaml`): egress to the
  `jellyfin` endpoints in `media` on 8096 only, and a default-deny ingress lane
  (`reserved:none`) because the job serves nothing. It carries its own label
  (`app.kubernetes.io/name: jellyfin-reconcile`) on purpose: under the server's
  selector it would inherit "TMDb on 443 only" and be denied the one call it
  exists to make.

## Known risk carried by this slice

`readOnlyRootFilesystem: true` on the official Jellyfin image is proven by the
image's own writes (`/config`, `/cache`, `/tmp`) and **observed live
post-merge** (2026-11-29: `Running` pod, effective `readOnlyRootFilesystem:
true` on server + SSO init containers, 0 restarts, `Ready=True`, serving
the reconcile API). If a future image fails on a write to the rootfs, the
correction is another writable `emptyDir` mount, not a blanket
`readOnlyRootFilesystem: false`.
