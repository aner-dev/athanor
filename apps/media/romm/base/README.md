# RomM — game catalog (`media` namespace)

Self-hosted ROM manager and web catalog over the homelab games library. **Reader
only**: this slice serves `media/games` read-only. The single writer of that
subtree is the DAT manager, never RomM.

- ODD: `odd/tasks/arr-stack-games.md` (S5 → T5/T6).
- Design decisions inherited: `docs/guides/arr-stack-topology.md` §Pata
  videojuegos, `docs/guides/arr-stack-standards.md` L0 + L3c,
  `docs/guides/arr-stack-games-enveloping.md`, ADR-128.

## Shape

| Piece | Value | Why |
|---|---|---|
| Vehicle | bjw-s `app-template` 5.3.0 via shared OCI pin | ADR-113: no upstream chart exists |
| Image | `rommapp/romm:5.4.1` + index digest | re-read with `crane` at authoring (2026-11-17); never `:latest`. Index `sha256:8677fb7b…274edf`, amd64 child `sha256:923a808b…9142f6` |
| Database | `mariadb:13.0.2` + index digest, **second controller of this release** | see §Database |
| Identity | `568:568`, `fsGroup 568`, `runAsNonRoot: true`, `umask 002` | the image ships no `User:` (it creates uid 1000 and runs as root otherwise), so pod-level 568 IS the identity contract |
| Strategy | `Recreate` | RWO `romm-data`, RWO `romm-db-data` and RWO `qbittorrent-data`: a surge pod cannot attach any of them |
| `/romm` | `longhorn-strict-local` 5Gi, `keep`, group `romm` | `resources/` (covers), `assets/` (**uploaded saves and save-states**), `config/` (`config.yml`) |
| `/romm/library` | `subPath media/games` of `qbittorrent-data`, **read-only** | producer-owned volume (`storage-management.md` Q2); a reader that writes there breaks hash-verifiability |
| `/var/lib/mysql` | `longhorn-strict-local` 2Gi, `keep`, group `romm` | catalog DB — a **renewable cache**, never an irreplaceable asset |
| `/tmp`, `/redis-data`, `/etc/nginx/conf.d`, `/run/mysqld` | `emptyDir` | read-only rootfs: nginx pid/temp paths + RomM zip cache, internal valkey dumps, the envsubst-rendered vhost, mariadbd socket/lock |
| Probes | liveness `GET /`, readiness `GET /api/heartbeat` | `/api/heartbeat` is unauthenticated and runs a real DB query, so readiness means "nginx + gunicorn + DB". Liveness deliberately does **not** depend on the DB |
| Exposure | `romm.athanor.local` → `internal-gateway/websecure` only, **behind the Authelia `ExternalAuth` filter** | ADR-119 + `docs/conventions/ui-authentication.md`; `media` is already named in `apps/authelia/base/networking/reference-grant.yaml`. RomM's own login stays enabled as the break-glass fallback |
| Egress | one lane: `romm-db:3306` | the only unavoidable flow. DNS is inherited from `ccnp-global-dns-egress`; no metadata provider, no OIDC discovery, no world |

## Database: in-pod MariaDB, and why not CNPG

**Two lines, as decided:** upstream's CI tests exactly `mariadb:13.0.2` +
`valkey:9.0.6` and nothing else, so a different engine is untested surface; and
under this leg's metadata protocol RomM's DB is a renewable cache (P0+P1), so
CNPG's backup/PITR machinery would be restoring something a re-scan rebuilds.

**No sqlite option exists.** `backend/config/config_manager.py` accepts only
`mariadb|mysql|postgresql` and `sys.exit(3)`s otherwise; `DB_HOST` is mandatory.
`/config` therefore cannot host the database.

**Non-root is not a guess, it is the entrypoint's own branch.** The official
image's entrypoint only takes its root-only path when `id -u` is 0; started as
568 it initialises the datadir *as* 568 (`mariadb-install-db`, no `--user`) and
never calls `gosu`. The image comments out every `user =` line in
`/etc/mysql/**/*.cnf`, so `mariadbd` stays 568. Consequences that are written
into `helm-release.yaml`: `/run/mysqld` (shipped 1777 in the image) and `/tmp`
need volumes once the rootfs is immutable, and the probe is
`healthcheck.sh --connect` — **not** `--innodb_initialized`, because that test
needs an authenticated socket query and uid 568 has no MariaDB account.

**One password, two accounts.** The entrypoint refuses to initialise without a
root password option, and the only non-logging alternatives are a random one
(printed to the log) or an empty one. So `MARIADB_ROOT_PASSWORD` and
`MARIADB_PASSWORD` read the *same* contract key. Root is `root@localhost` only
(`MARIADB_ROOT_HOST` unset) and the CNP admits 3306 from the RomM pod alone.

## Library is read-only, and it must stay that way

`scan.gamelist.export` and `scan.pegasus.export` default to `False`
(`config_manager.py:903` and `:916`, tag 5.4.1) and **must not be enabled**:
both write `gamelist.xml` / Pegasus metadata *into the platform directory*, i.e.
into `media/games`. Turning either on makes RomM a second writer, which voids
the single-writer design, breaks hash verification of the corpus, and lets a
catalog delete library files. Same reason the schedulers and the filesystem
watcher stay off: the writer is the DAT manager, not this pod.

Platform directories use the **reader's slug** (`snes`, `psx`, `ps2`, `gba`…) per
`arr-stack-topology.md` §Pata videojuegos: the path is a key, the human name
lives in metadata.

## Secrets

Two, both from the contract record `k8s/media/romm` (ADR-088) via
`security/external-secret.yaml`:

| Secret key | Consumer | Rotation |
|---|---|---|
| `auth_secret_key` | `ROMM_AUTH_SECRET_KEY` | `none` — signs sessions **and** encrypts client tokens |
| `db_password` | `DB_PASSWD`, `MARIADB_PASSWORD`, `MARIADB_ROOT_PASSWORD` | `none` — baked into the datadir at first start; a converge rotation would desync it |

Unset `ROMM_AUTH_SECRET_KEY` is silently *generated per start* by the image's
init script, which would log every user out on every restart.

## Precondition (blocks the deploy, not the PR)

1. `media/games` must exist **inside** the `qbittorrent-data` claim, owned
   `568:568`, **before** the first start. qBit's `init-data-dirs` creates
   `media` but not `media/games`; a missing dir makes the kubelet create it
   `root:root` for the subPath bind and uid 568 sees an empty, unreadable
   library. Seeding is a human/ops step — a reader must not chown the library.
2. The `k8s/media/romm` record must exist (`mise run bao:converge`) **before**
   this manifest merges, or the pod parks in `CreateContainerConfigError`
   (fail-closed by design).

## Backups

Longhorn daily snapshot + weekly S3 backup for the `romm` group, plus
`helm.sh/resource-policy: keep` on both claims. **The membership step is
imperative and not automated** (Longhorn does not copy a PVC label onto the
Volume), so after the first start, once per claim:

```sh
kubectl label volumes.longhorn.io <volume> -n longhorn-system \
  recurring-job-group.longhorn.io/romm=enabled
```

Until that runs, the jobs exist and protect nothing. `romm-data` carries the
irreplaceable bytes (saves/states); `romm-db-data` is a cache and a failed DB
restore is not data loss.

## Observability

**No metrics surface.** RomM exposes no Prometheus endpoint; probes answer for
liveness/readiness and there is no `VMServiceScrape`, no
`athanor.io/metrics-scrape` and no `athanor.io/gateway` label on this workload.

## Sizing / open items

- Both containers are the **Pequeño** tier (200m/256Mi → 500m/512Mi). The RomM
  container runs gunicorn (4 workers), nginx and valkey together: if the first
  full scan OOMs, the knobs are `WEB_SERVER_CONCURRENCY` / `SCAN_WORKERS` before
  the tier, and the number comes from metrics, not from this file.
- `romm-data` at 5Gi carries artwork **and** saves; re-check with `df` after the
  first full scan.
- **Identity-plane follow-up (out of this slice):** RomM speaks OIDC
  (`OIDC_*`), which would let the edge gate hand it the user instead of the
  current filter + native login. That needs a client registration on the
  identity plane — its own slice, per `ui-authentication.md`.
- **Save-sync (T11) is not built here.** When it lands, its client presents a
  RomM device token, so it needs its own `/api` rule *without* the filter (the
  navidrome `/rest` mould); the route file records this.
