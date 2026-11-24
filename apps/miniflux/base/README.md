# Miniflux workload

Internal RSS/news aggregator on `miniflux/miniflux:2.3.5` pinned by digest. All manifests are rendered
by `base/`; `production/` is a passthrough. This branch also adopts the app into
the live tree through `apps/kustomization.yaml`; no live mutation happens
before the PR is reviewed and merged.

## Decision provenance

- [Landing verdicts](../../../docs/research/rss-reader-selection.md) §7 —
  internal-only exposure, CNPG database, metrics scrape, stdout logs.
- [Chart vehicle](../../../docs/research/rss-reader-selection.md) §12 — bjw-s
  app-template via the shared OCI pin; the community chart was rejected because
  it lacks a digest key, defers PostgreSQL to a Bitnami subchart, and has no
  first-class workload policy. No upstream values were copied, recording the
  ADR-113 exception.
- [Fetch transport](../../../docs/research/rss-reader-selection.md) §13 and
  [sidecar verdict](../../../docs/research/rss-reader-selection.md) §14 —
  HTTP CONNECT in front of the Go fetcher, Tor as an unproven future chain.
- [Tracker](../../../odd/tasks/miniflux.md) — S2/S3/S4/S5/S6 decisions as
  narrowed for this slice.

## Current shape

- Namespace `miniflux`: network zone `apps`, `gateway: internal`, PSS
  restricted enforce/warn. The namespace opts into the baseline metrics-scrape
  ingress gate with `athanor.io/metrics-scrape: "true"` and the root-CA bundle
  with `trust.athanor.io/root-ca: "true"`; it has no S3 capability label
  (Barman deferred).
- App release: shared app-template OCI pin, exact image tag, no community
  chart, no chart-rendered Cilium objects. `DATABASE_URL` references the CNPG
  generated secret `miniflux-db-app` key `uri`; no secret value is stored here.
- Database: CNPG `miniflux-db`, one instance declaring `longhorn-strict-local`
  for data (5Gi) and WAL (3Gi), checksums on (ADR-145); CNPG-generated PVCs
  carry `velero.io/exclude-from-backup: "true"` via `inheritedMetadata.labels`.
  The live PVCs are still physically bound to the retired `longhorn-postgres`
  class — no backup/restore cutover has been performed. No `initdb.secret` is
  declared; CNPG generates `miniflux-db-app` and the workload reads its `uri`
  key.
- Network: Gateway ingress on `:8080`; app egress to the database on `:5432`,
  the in-cluster Authelia issuer on `:443` for OIDC, and `miniflux-gost:8888`.
  Both `HTTP_PROXY` and `HTTPS_PROXY`
  target that CONNECT listener, so Go sends http and https feed GETs through
  the proxy. The sidecar uses the same `gogost/gost:3.3.3` digest as the media
  proxy. The proxy policy admits only Miniflux pods inbound and world TCP
  80/443 outbound. No DNS lane is duplicated and no external-name peer rules
  are authored.
- Observability: `METRICS_COLLECTOR=1`, Service label
  `athanor.io/scrape-target: service`, `VMServiceScrape` on port `http` path
  `/metrics` every 30s. CNPG instances carry `athanor.io/scrape-target: pod`
  per ADR-051. Logs are stdout; no trace pipeline is wired.
  **No dashboard in this slice — reason:** there is no live traffic baseline
  yet, so a panel set would be speculation; add one after the first feed polls
  are measured.

## Feed registry (configuration as code)

`apps/miniflux/config/feeds.yaml` is the SSOT for categories and feeds; the
Miniflux UI is reserved for reading, starring and history review; the repo owns
the feed list. The API credential comes only from the `MINIFLUX_API_KEY`
environment variable, is passed to curl through its config stream (never argv),
and is never stored in the repo or printed by the tool. Run from the repo root:

- `scripts/rss-feed-reconcile.sh --check` — read-only drift report; exit 0 when
  converged, 1 when changes are needed.
- `scripts/rss-feed-reconcile.sh --apply [--refresh]` — create/update
  categories and feeds; optionally refresh every desired feed. Feeds are keyed
  by URL: a feed removed from the registry is disabled, never deleted, so
  reading history survives.
- `scripts/rss-feed-reconcile.sh --export path/to/opml.xml` — write the OPML
  backup from `GET /v1/export`. OPML is a backup, not the SSOT: `source_class`
  and explicit `enabled` need the YAML.

`MINIFLUX_URL` overrides the registry's `base_url` for an alternate instance.
`anime_manga` is the only category with `hide_globally: true`. Fixture tests are
in `tests/scripts/test-rss-feed-reconcile.sh` (no live API calls).

## User settings (configuration as code)

`apps/miniflux/config/user-settings.yaml` is the SSOT for per-user theme,
stylesheet and custom-JS defaults. Miniflux 2.3.5 has no global default-theme
environment variable: these are user fields changed with
`PUT /v1/users/{userID}`. The OIDC-created `authelia` account is the canonical
daily user; `admin` remains break-glass and keeps the same dark default. The
sky-blue CSS and lightweight highlighter live in `apps/miniflux/assets/`;
`user-settings.yaml` references them by repo-relative path and the reconciler
compares their SHA-256 hashes without printing their contents. Run with the
same temporary `MINIFLUX_API_KEY`:

- `scripts/miniflux-user-settings-reconcile.sh --check` — read-only drift report.
- `scripts/miniflux-user-settings-reconcile.sh --apply` — update declared theme,
  stylesheet and custom JS.

`MINIFLUX_URL` overrides `base_url`; `MINIFLUX_USER_SETTINGS` overrides the
registry path. Fixture tests are in
`tests/scripts/test-miniflux-user-settings.sh` (no live API calls).

For the current source/identity baseline and the ordered list of remaining RSS
setup gaps, see `docs/guides/miniflux-rss-setup.md`. For the re-check of server
alternatives, mobile clients and Headscale access, see
`docs/research/rss-alternatives.md`.

ADR-141 makes domain profiles category navigation, not identity switching:
the default unread view is politics/macro, and `anime_manga` is
`hide_globally: true`, visited deliberately by category navigation.
No extra Miniflux or Authelia users and no extra Miniflux instances serve reading
domains. Reopen ADR-141 for multiple humans, per-domain retention/auth, or
upstream host-bound profiles.

Manga sources mix official publisher feeds with the Crunchyroll News outlet and
explicitly labelled community feeds (MangaUpdates, marked
`source_class: commentary`). Dark Horse and Hakusensha XML parse directly but
Miniflux's gost fetcher receives 503 for both, so they are research gaps, not
active feeds. Other page-watch-only official pages remain research gaps because
Miniflux cannot consume a bare HTML page as a feed. The hermetic guard for the active verified entries is
`tests/scripts/test-rss-manga-sources.sh`.

## Storage strategy and rationale

Miniflux itself is stateless: there is no PVC and no local cache to preserve. Feeds, read state and settings live in PostgreSQL, so the only persistent volume belongs to the CNPG cluster.

- **Database vehicle: CNPG, not sqlite or an embedded DB.** The merged decision says verbatim: "PostgreSQL es requisito, no opción — eso es una feature acá porque ya existe el carril CNPG + Barman a `athanor-backups`". The community chart was rejected partly because it bundles Bitnami PostgreSQL with persistence disabled and would bypass that canonical lane. Repo storage doctrine maps multi-table, PITR-capable workloads to CNPG and keeps sqlite for small single-writer control-plane state (ADR-079 keeps sqlite only for headscale). Miniflux is a multi-user stateful web app whose feeds and read-state are relational, so sqlite would create a second database lane with no PITR and no existing backup contract.
- **Storage class and size:** `longhorn-strict-local` (ADR-145) for both data (5Gi) and WAL (3Gi), following the linkding small-app precedent in `docs/guides/storage-management.md` §5.1. Longhorn classes allow expansion, not shrinking. There is no Miniflux-specific measured data or retention study yet, so re-check the size after 48h of healthy feed data instead of treating 5Gi + 3Gi as proven.
- **Backup posture is a gap, not a pass:** the ODD spec asks for Barman to `athanor-backups` and ADR-047 reserves `athanor-media` for assets. The `k8s/miniflux/miniflux` admin payload now exists in `contracts/contract.yaml` (admin credentials); the native-OIDC client secret is projected from that same path by the ESO target. There is still no `barmanObjectStore` stanza and no `ScheduledBackup`. Storage doctrine §5.5 says a Cluster without `barmanObjectStore` does not merge, so this deployment currently deviates from the canonical floor. Closing the backup gap needs a human-approved backup payload change. No asset lane to `athanor-media` is wired either.
- **Why the CNPG workflow is demanded:** PostgreSQL is an input requirement of Miniflux, and CNPG is the repo's sanctioned Postgres operator, with the mandated Longhorn class, ADR-051 scrape labels and one upgrade/backup path. The cost is that a DB ingress CNP and a Barman payload are mandatory jobs here, not optional polish.

## Resource management

Authored envelope from `apps/miniflux/base/helm-release.yaml` and `apps/miniflux/base/helm-release-gost.yaml`:

| Component | CPU request | CPU limit | Memory request | Memory limit |
| --------- | ----------- | --------- | -------------- | ------------ |
| `miniflux` | 10m | 500m | 64Mi | 256Mi |
| `miniflux-gost` | 50m | 100m | 64Mi | 128Mi |
| `miniflux-db` (CNPG) | not declared in the Cluster spec | not declared | not declared | not declared |

Measured on 2026-11-22 from vmsingle via port-forward (endpoint `proven-live 2026-11-07`). Queries: `sum(rate(container_cpu_usage_seconds_total{namespace="miniflux",container!="",pod!=""}[5m])) by (pod,container)` and the same selector on `container_memory_working_set_bytes`, taken as an instant and as a 1h range at step 60s.

| Component | CPU now | CPU 1h max | RSS/working set now | Working set 1h max |
| --------- | ------- | ---------- | ------------------- | ------------------ |
| `miniflux` | 0.00027 cores | 0.00090 cores | 15.7Mi | 20.2Mi |
| `miniflux-gost` | 0.00008 cores | 0.00011 cores | 22.4Mi | 22.8Mi |
| `postgres` (`miniflux-db-1`) | 0.00843 cores | 0.00872 cores | 96.7Mi | 106.9Mi |

Caveat: at measurement time the app container was running but not serving because the DB ingress path was missing, so its numbers are startup/idle, not steady-state. Re-measure after that path is fixed and before retuning. The current limits leave deliberate headroom (app peak CPU ~0.001 cores against 500m, peak memory ~20Mi against 256Mi); `docs/conventions/hardware-limits.md` asks for 48h of measured data before adjusting the envelope, and these values sit below its generic tiers because this workload is still tiny.

## Deviations and deferred gates

1. **Native OIDC replaces the edge auth filter.** Miniflux now runs
   `OAUTH2_PROVIDER=oidc` against the in-cluster Authelia issuer
   (`auth.athanor.local` → `10.43.250.10`, root CA from trust-manager):
   "Sign in with Authelia" returns a real Miniflux session, and identity is
   checked once in the app (ADR-119). The HTTPRoute ExternalAuth filter is
   gone. Local Miniflux auth stays enabled as break-glass. The ESO
   `miniflux-admin` target projects `oidc_client_secret` from
   `k8s/miniflux/miniflux`; the `groups` claim maps `admins` to the Miniflux
   admin role.
2. **Image digest gate (closed in PR #800).** The first attempt found
   `miniflux/v2:2.3.5` unresolvable (Docker Hub 401 / GHCR 404). The verified
   reference is `miniflux/miniflux:2.3.5`, digest
   `sha256:8fd6c3c434ecc3d4083306f83e03c0bb74c632e0f8378da5ead7e1773b0b89c9`,
   now pinned in the HelmRelease and asserted by
   `tests/scripts/test-miniflux-fetch-and-scrape.sh`.
3. **Barman/backup contract gate.** The `k8s/miniflux/miniflux` admin payload
   exists, and the ESO target reads the native-OIDC client secret from that
   same path, but it is not a backup payload: no backup stanza, no backup
   schedule, no S3 namespace
   label and no S3 writer label are added. Adding backup properties is a
   human-approved contract change; until then the database has no off-site
   backup.
4. **Tor / leak-proof gate.** `miniflux-gost` is HTTP CONNECT fail-closed by
   policy — the app has no world lane — but it is **not anonymous**: requests
   leave from the residential IP. No Tor daemon is deployed because no Tor
   image digest was verified. Remote DNS behavior, chain fail-closed behavior
   and a real leak check remain unproven until the disposable-cluster lane
   runs them.

## Residual verification items

- Confirm Miniflux serves `/metrics` on the same `:8080` listener used by the
  Service; if the release exposes a separate metrics listener, the scrape
  endpoint needs a second port in a follow-up.
- Static config now sets both `HTTP_PROXY` and `HTTPS_PROXY` to the gost
  listener and `tests/scripts/test-miniflux-fetch-and-scrape.sh` pins the
  proxy-only CNP shape. Live proof of CONNECT for HTTPS feeds and of the SSRF
  private-network deny is still deferred to a cluster with external egress.
- Confirm CNPG generated `miniflux-db-app` with a `uri` key after adoption;
  no secret value is stored in this directory.
- Re-measure CPU and RAM after the DB ingress path is fixed and feed polling
  reaches steady state; the 2026-11-22 numbers predate that condition.
