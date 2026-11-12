# Prowlarr — tracker/indexer SSOT (arr-stack L2)

Workload: `prowlarr` in namespace `media`, deployed as an app-template
HelmRelease. Plan and evidence: `odd/tasks/prowlarr.md`.

## Why app-template and not a chart

Prowlarr ships no first-party Helm chart and no official image: the upstream
repo has no `charts/` or `Chart.yaml`, `prowlarr.com/helm-charts/` is a stub, and
the Servarr wiki documents Docker only, naming exactly two maintained third-party
images. ADR-113 then points at bjw-s `app-template` on the shared OCI pin, which
is what this manifest uses. There is no chart source or mirror entry to add.

Image: `lscr.io/linuxserver/prowlarr` (LinuxServer.io). Tag and digest are read
from the registry at authoring time, never guessed — Renovate keeps them honest.

## Access

**No HTTPRoute.** Prowlarr is Tailnet-only by decision (S6): it serves nothing to
the internet and has no consumer inside the cluster yet. Reach it with

```sh
kubectl -n media port-forward svc/prowlarr 9696:9696
```

or over the tailnet. Health is `GET /ping` (anonymous, 200 `{"status":"OK"}`);
`/api/v1/*` requires the API key.

## Observability: metrics absence declared

Prowlarr exposes **no** `/metrics` endpoint — upstream has no metrics controller
and no Prometheus surface. Per the family rule (headplane precedent) the absence
is declared here instead of faked:

- there is no `VMServiceScrape`/`VMPodScrape` for Prowlarr and no
  `athanor.io/probe: blackbox` on its Service, because there is nothing to
  scrape and no HTTP listener worth probing;
- what you *can* observe: pod liveness/readiness on `/ping`, and container logs
  through the standard pipeline.

Note the namespace-level split: `media` **does** now carry
`athanor.io/metrics-scrape: "true"`, but not for Prowlarr — that label exists
because the sibling workload (qBit) holds a real blackbox target, and
`ccnp-metrics-target-ingress` is keyed on the namespace label, not on the
workload. It admits vmagent + blackbox into the namespace; nothing is collected
from Prowlarr until a scrape object exists here.

## Storage and backup

`/config` is a chart-managed 1Gi PVC on `longhorn-strict-local` (sqlite belongs
on strict-local, never on the media class), kept across `helm uninstall` by
`helm.sh/resource-policy: keep`, and enrolled in the `prowlarr` Longhorn
RecurringJob group (daily snapshot, retain 7; weekly S3 backup, retain 4).

Prowlarr mounts **no** `/data`: it indexes, it does not move files.

Decided trade-off: `/config` *is* in the weekly S3 lane, because it holds the
app-minted API key, the indexer set and the sync level — losing the node would
otherwise mean rebuilding indexers by hand with nothing to restore. The accepted
consequence is that indexer credentials typed in the UI live in that sqlite and
therefore travel to `athanor-backups` until indexers move to contract-driven
config (recorded in `docs/guides/arr-stack-standards.md` L0).

## Secrets

The Prowlarr API key is **minted by the app on first boot**, not by us
(`ApiKey => _authOptions.ApiKey ?? GetValue("ApiKey", GenerateApiKey())`). The
`ExternalSecret` and the adoption ceremony land in T5 of the feature document;
nothing in this slice carries secret material.

## Egress: enumerated tracker set

The CNP allows 443 to two disjoint host sets. First, the three hosts Prowlarr
contacts on its own — `indexers.prowlarr.com` (definition sync),
`prowlarr.servarr.com` (cloud/update API), `releases.servarr.com`. Second, the
**18 tracker FQDNs** of the written indexer set (S1, operator decision
2026-11-12, amended L16): Nyaa.si 5, YTS 6, LimeTorrents 5, AnimeTosho 2 — the
AnimeTosho pair includes `feed.animetosho.net`, the definition's API host,
which is *not* in its `links:`, and YTS brings `movies-api.accel.li`, its
definition's API-host default (L16 finding), likewise not a site `links:`
entry. Every FQDN is a verbatim value of the Prowlarr definition named in
the CNP comment; nothing is inferred.
DNS is inherited cluster-wide and never opened per workload.

Inbound, the only admitted peer is the arr family itself: pods in namespace
`media` on `9696/TCP`, selected by the ADR-040 namespace sub-prefix. There is no
family-level CCNP and none is planned — network policy does not govern mounts,
and every CCNP in this repo is platform. A Gateway lane exists only if a future
slice adds an HTTPRoute.

**Tracker egress is written.** Prowlarr starts, serves, updates definitions, and
can index the four ticked trackers. The set is **enumerated, never
`toEntities: [world]`** (S8): qBittorrent holds the world lane because it talks
to arbitrary peers, trackers and DHT, and that argument does not transfer to a
service that concentrates every indexer API key. All four indexers are
**public**, matching the current account posture — zero private torrent or arr
accounts as of 2026-11-12 (S2) — so no private-tracker domain appears until one
is ticked.

Deliberately out of the rule, each with a recorded reason: **1337x** stays
behind the deferred FlareSolverr workload (T12/S4 — its definition reports
sustained IP blocking and an unauthenticated fetch got HTTP 403, and a solver is
an unenumerable egress by construction, so it lands as its own workload or not
at all); **The Pirate Bay** (18 links) and the two **Kickass** clones are Phase
2, opened only on measured misses, never preemptively; **EZTV** is TV-only;
**Tokyo Toshokan** / **ShanaProject** are outside the S1 set; and
**TorrentGalaxy**, **RARBG**, **BitSearch**, **SolidTorrents**, **SubsPlease**,
**Nyaa Pantsu** and **AniDex** have no definition in Prowlarr today, so there is
no host to enumerate. A single indexer with non-enumerable rotating domains may
later get a documented per-indexer exception; a blanket world rule never.
