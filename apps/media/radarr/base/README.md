# Radarr (movies library manager)

Owns: monitor movies, grab direct to qBittorrent, import, rename. It is the
**only** writer of the movie library: anything copied into
`/data/media/movies` by hand bypasses the pipeline and Radarr will never see it
(use `Wanted → Manual Import`, S2).

Layer map and the surrounding pipeline: `docs/guides/arr-stack-standards.md`
(L0–L4). Feature doc: `odd/tasks/radarr-deployment.md` (specs S1–S11).

## Depends on

- **Prowlarr** pushes the indexer set into Radarr over the API
  (`Add and Remove Only`), and Radarr searches the Torznab proxies Prowlarr
  hands it. Prowlarr → Radarr is the reciprocal pair of CNP lanes
  (`apps/media/base/networking/cnp.yaml` + `networking/cnp.yaml`); both ends
  must allow or the sync reads `POLICY_DENIED` against a healthy pod.
- **qBittorrent category `radarr-movies`** with save path
  `/data/torrents/complete`, created in the qBit UI. The download client is
  pointed at that category — it is a click-ops precondition, not a manifest,
  and it does not exist yet (qBit is frozen until the VPN month).
- **TMDB reachability.** Radarr is blind without the metadata plane; "Radarr
  cannot find the movie" is a question about the FQDN egress path, not about
  Radarr configuration. That path is inert today (below), so it is the first
  thing to re-test after the fix — never a reason to widen the policy.

## Idle-until-VPN posture (S7)

Nothing downloads before the VPN month: qBittorrent's replicas stay at 0, the
download client is not configured, and Radarr idles with an empty library. The
acceptance for this slice is the envelope being healthy — that is the whole of
it. Indexers synced and the wanted list are deferred (T2b) and never marked
done while the FQDN defect stands.

## Invariants (do not "optimise" these)

- **One mount, no subPath.** `qbittorrent-data` is mounted once at `/data`
  (S4). subPath returns `EXDEV` on `link(2)` — live-proven — and turns every
  import into a full copy. Jellyfin may use subPath later because it mounts
  read-only and never creates a link.
- **Download dir and library root share the filesystem.**
  `/data/torrents/complete` → `/data/media/movies`. `Remote Path Mappings`
  bridges containers, never filesystems.
- **The root folder is created by the init container**
  (`init-media-movies`), not by hand and not by Jellyfin: kubelet does not
  create subdirs under a single mount, so the writer owns its own root.
- **No API key in this envelope, on purpose (S6).** `RADARR__AUTH__APIKEY` is
  absent because the key arrives with its contract record
  (`k8s/media/radarr`, property `api_key`) and its ExternalSecret, in a
  separate change. A `secretKeyRef` to an unsynced Secret parks the pod in
  `CreateContainerConfigError`; absent is fail-closed on *nothing*, where a
  dangling reference is fail-closed on a missing object. Never read the
  app-minted key back out of `/config/config.xml` — that read is MATERIAL and
  creates a split-brain key.
- **stable only.** `7.0.3.10918-ls328` is the release channel; `develop` and
  `nightly` migrate the DB one way.

## Metadata FQDN lane is inert today

The `toFQDNs` egress lane (`api.radarr.video`, `api.themoviedb.org`,
`radarr.servarr.com`, `releases.servarr.com`) is declared and **does not
work**: every FQDN lane in this cluster is dead under the platform hand-off
defect (`EHOSTUNREACH` with `cilium_fqdn_selectors > 0` and zero proxy
receipts — `odd/tasks/fqdn-egress-recovery.md`). The lane is in place so the
datapath fix needs no manifest change. Do not cite it as reachability, and do
not replace it with a world lane to "make it work".

## Not here on purpose

- No external HTTPRoute: internal gateway only (`radarr.athanor.local`).
- No metrics endpoint/scrape: Radarr exposes none (the `media` namespace
  carries the cluster-wide scrape/perimeter labels for qBit's blackbox target).
- **Knowledge/metadata enrichment is NOT part of the library.** No tool embeds
  or rewrites tags inside `/data/media/movies`: rewriting a file creates a new
  inode and orphans the seeded torrent (the invariant measured on the Lidarr
  slice). The cinema knowledge layer lives in the personal vault annex
  (`~/pkm/anexos/fuentes-cine/`), and Jellyfin resolves metadata downstream.
