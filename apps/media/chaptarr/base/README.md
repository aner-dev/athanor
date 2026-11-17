# Chaptarr — literature pilot, import-only (arr-stack L3d)

Workload: `chaptarr` in namespace `media`, deployed as an app-template
HelmRelease. Rung: `docs/guides/arr-stack-standards.md` L3d. Plan and evidence:
`odd/tasks/literature-realm.md` (S1, S8, T7).

**Phase A acquires nothing.** This is not an incomplete deployment, it is the
design: there is no book indexer in Prowlarr, indexer admission is gated by
`docs/guides/torrent-provider-criteria.md`, and the whole point is to find out
whether a self-declared beta survives the human's real corpus before any
acquisition question is opened.

## Why app-template and not a chart

Chaptarr ships Docker only. Upstream's own Getting Started says "Docker is
currently the only supported way to run Chaptarr", releases carry no native
packages, and the only Helm material that exists is an unmerged third-party
branch pinned to a stale `appVersion`. ADR-113 then points at bjw-s
`app-template` on the shared OCI pin — path 2, the chartless vehicle — which is
what this manifest uses. There is no chart source or mirror entry to add.

Image: `chaptarr/chaptarr` (Docker Hub, upstream's own repository). Tag and
digest are read from the registry at authoring time, never guessed: `0.9.1000`,
index digest `sha256:7bc5774c…944c`. `latest` and `develop` are never pinned —
upstream promotes `latest` *after* it has run on `develop`, so `latest` is a
moving alias and `develop` is the bake channel.

## Access

**No HTTPRoute, no gateway exposure, port-forward only.** Phase A has no
consumer inside the cluster and no reason to own a hostname: an exposed pilot is
an always-on third-party metadata client with an unproven database.

```sh
kubectl -n media port-forward svc/chaptarr 8789:8789
```

Then open `http://localhost:8789`. First launch asks you to set the admin
username and password; the API key is app-minted into `/config/config.xml`
(`/ping` is anonymous, `/api/v1/*` requires the key).

The CNP admits two lanes (the reserved `ingress` identity, and namespace
`media`) so that Phase B's HTTPRoute needs no policy edit. Port-forward
terminates at the kubelet before the pod's policy is evaluated, which is the
same reachability path Prowlarr and Navidrome document with those two lanes and
no extra rule.

## Storage and mount contract

`/config` is a chart-managed 2Gi PVC on `longhorn-strict-local` (sqlite belongs
on strict-local, never on the media class), kept across `helm uninstall` by
`helm.sh/resource-policy: keep`, and enrolled in the `chaptarr` Longhorn
RecurringJob group (daily snapshot retain 7; weekly S3 backup retain 4).
Membership needs the imperative Volume label — see
`storage/recurring-jobs.yaml`; the PVC label alone protects nothing.

`/data` is the **writer** mount: the whole `qbittorrent-data` claim, no
`subPath`, read-write. Chaptarr is the single writer of `media/books` because it
is the thing that imports into it, and the writer shape is what keeps
`link(2)` working between `torrents/complete` and `media/books` in Phase B.
Adding a `subPath` here would return `EXDEV` and silently degrade every import
to a full 2× copy — the L0 invariant, not a style choice.

`media/books` is created by the `init-media-books` initContainer (`mkdir -p` +
`chown -R 568:568` + `chmod -R 775`), following Lidarr's `init-media-music`
precedent: kubelet does not create subdirs under a single mount, and nothing in
the fleet creates this one. Only the *kind* root is created — which root folders
exist inside it (`media/books/ebooks`, …) is declared in the Chaptarr UI and
created by the app as uid 568. `media/audiobooks` stays reserved: ADR-121 keeps
audiobooks in Audiobookshelf.

Identity: pod-level `runAsUser/runAsGroup/fsGroup: 568`, `fsGroupChangePolicy:
OnRootMismatch`, `seccompProfile: RuntimeDefault`, `UMASK=002`, container-level
`runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `drop: [ALL]`,
`allowPrivilegeEscalation: false`, `/tmp` on `emptyDir`. The image's entrypoint
has a root branch (chown `/config` + `gosu`) and a non-root branch (skip
user management, require `/config` writable, `exec`); this pod takes the
non-root one, so no root and no capabilities are needed at runtime.

## Observability: metrics absence declared

Chaptarr exposes **no** `/metrics` endpoint — it is a Servarr-family app with no
Prometheus surface. Per the family rule (headplane precedent) the absence is
declared instead of faked:

- no `VMServiceScrape`/`VMPodScrape`, and no `athanor.io/probe: blackbox` on the
  Service, because there is nothing to scrape;
- what you *can* observe: liveness/readiness on `/ping`, and container logs
  through the standard pipeline. `System > Health` in the UI is the app's own
  view, not a scrape target.

## Phase A exit criteria

The pilot is a question, so it needs an answerable ending.

**What it proves** (all reachable with zero acquisition surface):

1. The image boots as uid 568 on this cluster with an immutable rootfs and an
   emptyDir `/tmp` — or it does not, which is itself the finding.
2. `/config` is genuinely the state: sqlite databases and `config.xml` are
   created there, survive a pod delete/restart (`strategy: Recreate`), and the
   Longhorn volume holds them across a node-level interruption.
3. The mount contract is real: `/data/media/books` is visible and writable as
   568 through the shared claim, with no `subPath` in the path from claim to
   library root.
4. The beta's write path against **this** library: whether large author/library
   imports leak SQLite write transactions (#119) and whether EPUB bundles are
   matched to the wrong book (#376) — measured on a real corpus, not on fixtures.
5. Restart hygiene: a `Recreate` pod comes back into the same databases without
   migration damage, which is the property that decides whether a Phase B
   (acquisition) is even allowed to be designed.

**What it cannot prove, by design:**

- **Nothing about acquisition.** No indexer, no download client, no Prowlarr
  sync, no qBittorrent wiring. "Configure the indexer" is the wrong diagnosis:
  the indexer does not exist, and admitting one is a separate slice gated by the
  provider criteria.
- **Nothing about reading.** Chaptarr has no OPDS: it is acquisition, identity
  and organization, not a reader. A literature rung that a phone can read needs
  its own reader decision, which this pilot does not make.
- **Nothing about audiobooks.** Out of scope (ADR-121): `media/audiobooks` is
  not mounted and not created.

**Kill switch** — retire the pilot without losing anything:

1. Remove `../chaptarr/base` and `../chaptarr/base/storage` from
   `apps/media/production/kustomization.yaml` and let Flux prune. Because of
   `helm.sh/resource-policy: keep`, `/config` **survives** this step.
2. Delete the `chaptarr` RecurringJob pair (`storage/recurring-jobs.yaml`) only
   after deciding whether the databases are worth keeping.
3. The library is untouched: the EPUBs live on the shared `qbittorrent-data`
   claim as plain files under `media/books`, owned 568:568, and they were never
   inside the app. Any reader that can take a folder can take over from here.
4. No data is locked in the app: `/config` is sqlite + a config file, both
   readable by `sqlite3`/`cat` without Chaptarr running, and `System > Backup`
   can export them while it is.

The one irreversible step would be pointing Chaptarr at a library root and
letting it *rename/move* files — that is why the recycling bin stays on and why
the pilot is import-only: a beta that only reads and indexes can be uninstalled,
a beta that reorganized 400 GB cannot.

## Secrets

The API key is **minted by the app on first boot**, not by us, and lives in
`/config/config.xml`. Nothing in Phase A carries secret material: no
`ExternalSecret`, no SOPS, no indexer keys (there are none). Adopting the key
into OpenBao is a later slice, and it must be adopted *from* the record — never
minted twice — or the app and its consumers disagree.

## Egress: one in-cluster peer, never a `toFQDNs` lane

The pod's only egress peer is the in-family **gost forward proxy** on `:8888`
(`networking/cnp.yaml`), driven by `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY` in the
envelope. gost makes the outbound call under its own policy
(`apps/media/gost/base/networking/cnp.yaml`), so this pod never needs a world
lane.

**This replaced a `toFQDNs api2.chaptarr.com` rule, and the replacement is the
lesson worth keeping.** Every FQDN lane in this cluster is dead:

- `docs/adr/122-l7-dns-egress-standard.md` — a `toFQDNs` peer without
  `rules.dns` never learns (lookups dropped, cache empty), and with the
  redirect installed the proxy still stayed mute. Decision 1: **never
  `toFQDNs` alone**. Decision 3: gate every rollout on a green canary — that
  canary is **red** (`docs/adr/INDEX.md:74`).
- `docs/til/2026-11-15-dns-proxy-engage.md:5` — "`toFQDNs` egress never worked
  on this cluster".
- Ten workloads carry authored FQDN lanes and **none** has evidence of carrying
  a packet; radarr's and lidarr's own headers say `FQDN proxy received=0,
  cache empty`.

The arrs solved it with gost (`apps/media/radarr/base/README.md`, "Metadata
path: `toFQDNs` inert, gost live"). This pilot now does the same, and the net
effect versus the FQDN version is **strictly narrower**: one in-cluster peer on
one port instead of a name-resolution-dependent grant.

If a future image stops honouring the proxy env trio, the failure is a clean
`407`/connection error at `gost.media.svc.cluster.local:8888`, not a silent
direct leak — the CNP has no world lane to leak into.
