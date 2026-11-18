# ADR-123: Soulseek Engine Choice — slskd + soularr Bridge, Import Stays Lidarr's

- **Status:** Proposed
- **Date:** 2026-11-13
- **Deciders:** Aner
- **Technical Domain:** arr-stack media (Soulseek lane)

## Context

The acquisition architecture is **two lanes converging on one import**
(D1, [music-acquisition-rationale.md](../research/music-acquisition-rationale.md)):
torrent for the well-seeded bulk, Soulseek for the demand-bound long tail
(the classical repertoire the trackers do not hold). Lidarr owns wanted +
grab + import + rename, and Beets owns classical metadata after the import
(D2) — the split the `arr-music` skill (L3b) validates.

That architecture names the destination, not the vehicles. Two choices were
still open, and the lane cannot land without them:

1. **Which daemon exposes Soulseek to the cluster.** Soulseek is a
   client/server protocol with a peer-listening port; something has to hold
   the account, the share cache and the transfers. `slskd/slskd` (AGPL-3.0,
   v0.26.2, 2026-10-23; web UI + `/api/v0` with `X-API-Key`, `feature.swagger`,
   `/metrics`, webhooks) is the only candidate that publishes images with an
   API and no chart — [soulseek-lane.md](../research/soulseek-lane.md) §1.
2. **Which bridge turns Lidarr's wanted list into slskd transfers.** Lidarr
   has **no native Soulseek support**: the supported-protocols wiki lists
   none, and `Lidarr/Lidarr#444` was closed without implementation
   (research §3). Every candidate is therefore third-party, and they split by
   *where they run*, not by feature count: outside Lidarr (a script that calls
   both APIs), or inside it (a plugin).

The deciding constraint is not features — it is **the Lidarr channel this
homelab runs**. S1 of `odd/tasks/soulseek-lane.md` fixes Lidarr **stable**;
plugin routes (`Lidarr.Plugin.Slskd`, and the native Soulseek plugin sitting in
Lidarr `develop`) require **nightly**, because plugins are not in stable
(research §3). Adopting a plugin would drag the entire import half of the
lane — the half L3b owns — onto a nightly track for a bridge's convenience.

Two further forces bind the choice:

- **Ethics enforce the idle shape.** No P2P without a VPN; the paid month is
  not bought (D4, lane doc). So the lane ships *idle*: `flags.no-connect`, no
  world egress, no world ingress on the peer port — recorded as the T1
  decision inside [cnp.yaml](../../apps/media/slskd/base/networking/cnp.yaml).
- **`aurral` exists and is unevaluated.** It reads as a discovery→acquire→play
  product with its own library and Lidarr *optional* (research §5, D8, and the
  open Q3), which is a different shape from a bridge, not a better one. It is
  not decided here.

## Decision Drivers

- **The import contract must not move.** Soulseek is an access lane whose value
  is replaceability: the import stays Lidarr's (L3b), so the lane can be
  swapped or dropped without touching the library pipeline.
- **Run on the channel the import half already chose.** A bridge that forces
  nightly on Lidarr forces it on import, tagging and the arr-stack upgrades —
  cost paid three layers away from the feature that asked for it.
- **Verified mechanics beat feature breadth.** soularr's behaviour is
  readable in `soularr.py`: paginated wanted read (`missing` /
  `cutoff_unmet`), `transfers.enqueue` against slskd, mutagen tagging, then
  `DownloadedAlbumsScan` + poll (timeout 3600). Tubifarry is the richer
  product, and that is exactly why it is deferred rather than adopted blind.
- **One credential, one rotation** (ADR-088). The bridge authenticates to
  slskd; it must not own a second copy of the same key.
- **The idle release must be honest.** A lane that cannot transfer should not
  hold a half-open door (world egress or an advertised peer port) that a later
  diff would quietly open.

## Decision

1. **`slskd` is the Soulseek access layer.** Nothing else holds the account,
   the share cache or the transfers; the pod is the only place that speaks
   Soulseek. Envelope: `apps/media/slskd/base/` — chartless app-template
   (ADR-113), identity via `nameOverride` (ADR-085 mechanism B), `Recreate`
   against a single `/app` claim (`longhorn-strict-local`, `resource-policy:
   keep`, ADR-098), downloads on the shared `qbittorrent-data` claim mounted
   whole at `/data` (ADR-114, hardlink contract), `568:568` + `UMASK 002`.
2. **`soularr` (`mrusse/soularr`) is the accepted v1 bridge.** It runs as a
   supervisor loop (`SCRIPT_INTERVAL`, pinned at 3600s) outside Lidarr:
   wanted → slskd → `DownloadedAlbumsScan`. Envelope:
   `apps/media/soularr/base/`, same `568:568`, read-only view of
   `soulseek/complete`, no Service and no route (nothing calls it).
3. **The bridge is a thin integration, not part of the import contract.**
   Import stays Lidarr's (L3b): soularr asks Lidarr to scan; it does not
   import, rename, or decide metadata. Swapping the bridge is a one-workload
   change, and that is the property this ADR is buying.
4. **The plugin routes are rejected, and Tubifarry is deferred rather than
   rejected.** `Lidarr.Plugin.Slskd` and the native Lidarr plugin lose on the
   nightly requirement (see Considered Options); Tubifarry loses on nothing
   except scope — nightly plus a Codec Tinker conversion surface that a
   FLAC-only library must keep OFF or audit. It is the recorded successor if
   nightly becomes necessary for another reason.
5. **`aurral` is an OPEN candidate and this ADR does not decide it.** Deep
   analysis runs outside this slice (Q3). Until that verdict exists, aurral is
   the named trigger for a revisit of element 2 — a revisit is a new ADR
   superseding this one, never an edit.
6. **The lane ships idle, and the idle shape is a decision.**
   `SLSKD_NO_CONNECT=true` plus **no world lane in either direction** in
   [cnp.yaml](../../apps/media/slskd/base/networking/cnp.yaml): no P2P
   presence, no home-IP exposure, no share traffic. `listen_port` is frozen at
   50300 now so that purchase time is a policy diff, not a config change that
   moves a port peers must reach. The sanctioned purchase-time shape —
   slskd in the VPN pod's netns (`apps/media/qbittorrent` mold) with
   `integrations.vpn` port-forwarding — and the rejected alternative
   (direct world egress + world:50300 ingress, which exposes the home IP) are
   recorded in that CNP, not here.
7. **One contract payload for the API key.**
   `secret/data/k8s/media/slskd` (API_KEY / WEB_PASSWORD / JWT_KEY) feeds both
   pods; soularr projects `SLSKD_API_KEY` from the same Secret and owns no
   copy. The Soulseek network identity (`SLSK_USERNAME` / `SLSK_PASSWORD`) is
   deliberately absent until the VPN month — a credential that exists before
   the network does is a secret nobody rotates.

## Consequences

### Positive

- **Lidarr stays stable.** The import half of the lane — the part with the
  real blast radius — is not dragged onto nightly by a bridge.
- **The lane is replaceable by construction.** The bridge touches two HTTP
  APIs and one shared directory; nothing downstream of the import references
  it.
- **The ethical line is enforced by policy, not by discipline.** Removing
  `no-connect` without the tunnel shape is precisely what the CNP is written
  to prevent, and the reason is in the file rather than in a session log.
- **One rotation.** Rotating the slskd key rotates it for both workloads at
  once; there is no second copy to find later.
- **The rich alternative is deferred with evidence, not dismissed.** Tubifarry
  can return with a nightly trigger and a Codec Tinker audit; the record says
  so.

### Negative / Trade-offs

- **The lane ships without capability.** Idle is a correct state, not a
  working one: no presence, no transfers, no acceptance evidence beyond the
  UI/API surface.
- **The full loop waits on L3b, and it says so loudly.** With Lidarr absent,
  soularr reaches nothing and logs a failed sync **every interval** — the
  interval is pinned at 3600s partly so that signal does not flood the log
  pipeline. `disable_sync = False` is deliberate: a `True` would hide the very
  failure T3 wants to see.
- **Half the integration is Lidarr's, and therefore L3b's.** soularr's config
  carries the *paths inside the Lidarr container* and `download_dir`
  (`config/config.ini.tmpl`), and its import step presumes Lidarr mounts the
  shared claim the same way (one `/data` mount, no subPath — ADR-114). L3b
  owns keeping that half true; this ADR pins only the Soulseek side.
- **Upstream is small and unpartnered.** soularr is a script plus a supervisor
  loop (~1k stars, one repository), not a download client with a plugin
  contract; a Lidarr API or wanted-format change breaks the bridge, which is
  at least the cheapest place to break.
- **Weak liveness signal by design.** soularr gets no probes (a supervisor
  loop whose child legitimately does not exist between intervals), and
  upstream's overlapping-run guard skips silently — silence in the logs is the
  observable, so the loop needs watching rather than restarting.
- **The API key is passed whole (Administrator)**, because role/CIDR can only
  be expressed as a `role=..;cidr=..;key` tuple and not through the env
  variables this release uses. The perimeter is the CNP (gateway + `media`
  family only), not upstream's CIDR filter — which slskd documents as
  unreliable behind an ingress, since it has no `X-Forwarded-For` support by
  design.
- **A denied world lane is a standing invitation.** The next person who wants a
  transfer and sees a red policy will be tempted to write all-ports-to-world;
  the CNP comment exists to make that diff reviewable, not to make it
  impossible.
- **`aurral` may still change the answer.** This record decides a bridge for a
  Lidarr-owned import; if aurral's own library wins, the decision becomes
  history rather than wrong.

## Considered Options

| Option | Where it runs | Why not (v1) |
|---|---|---|
| **`soularr`** (accepted) | outside Lidarr, script on `SCRIPT_INTERVAL` | — chosen: runs against Lidarr **stable**, mechanics verified in source, same PVC/`fsGroup` |
| `Lidarr.Plugin.Slskd` (allquiet-hub) | indexer + download client inside Lidarr | requires Lidarr **nightly** (plugins are not in stable) + slskd ≥ 0.26.0; thinner feature set than Tubifarry at the same nightly cost |
| Native Lidarr Soulseek plugin (`develop`) | inside Lidarr | same nightly requirement; not released |
| `Tubifarry` (MIT) | plugin, indexer + download client + extras | **deferred**, not rejected: nightly, plus a Codec Tinker conversion path a FLAC-only library must keep OFF or audit |
| `slusk` (hyzr-dev) | own Go client with its own Postgres state | 16★, single author, slskd support experimental — immaturity, not the nightly argument |
| `aurral` | discovery + acquisition + own library | **open**, deep analysis outside this slice; it decides itself later |
| direct world egress + world:50300 ingress | on the slskd pod | rejected: exposes the home IP and buys nothing the tunnel shape does not do better (see the CNP) |

## Related ADRs

- ADR-113 (Chart Vehicle Default) — both envelopes are chartless app-template,
  since slskd and soularr publish images and no chart.
- ADR-085 (app-template Workload Identity Standard) — mechanism B
  (`nameOverride`) is what makes this lane's CNP `endpointSelector`s narrow.
- ADR-114 (arr-stack Media Storage Strategy) — the shared `/data` claim and the
  no-subPath rule the hardlink import depends on.
- ADR-117 (Capability-Class Privileged for the Media Namespace) — the `media`
  namespace posture these two pods are admitted under.
- ADR-116 (NUNCA WAV — FLAC as master archive) — the lossless rule that makes a
  conversion-capable plugin (Codec Tinker) a liability to audit rather than a
  feature to enable.
- ADR-088 (Secret Payload Contract) — `k8s/media/slskd` is the single payload
  behind both pods; no second copy of the API key.
- ADR-081 (Cilium Selector Implementation Standard) — the selector mechanics
  and the cluster-wide DNS baseline corollary the lane's CNPs inherit instead
  of duplicating.
- ADR-098 (Helm-Managed PVC Lifecycle) — `helm.sh/resource-policy: keep` on
  `/app`, so a release uninstall cannot take slskd's state with it.
- ADR-053 (ADR Lifecycle Standard) + ADR-055 (ADR Governance Standard) — the
  metadata and INDEX rules this record is written under.

## References

- `odd/tasks/soulseek-lane.md` — S1 (the decision this ADR records), S2/S3
  (envelope specs), S6 (the mandate to write it as an ADR), T1 (the egress
  decision).
- `docs/research/soulseek-lane.md` — §1 slskd, §3 the bridge candidates and
  their nightly constraint, §5 the four out-of-scout repositories (Tubifarry,
  sockseek, aurral, SeekerAndroid).
- `docs/research/music-acquisition-rationale.md` — D1 (two lanes, one import),
  D4 (Soulseek rides the VPN plane), D5 (bridge recommendation), Q1/Q3 (the
  operator's open questions).
- `apps/media/slskd/base/networking/cnp.yaml` — the egress decision, the
  purchase-time tunnel shape, and the rejected direct-egress alternative.
- `apps/media/slskd/base/` + `apps/media/soularr/base/` — the implementation
  this record governs (`helm-release.yaml`, `security/external-secret.yaml`,
  `config/config.ini.tmpl`).
- Upstream: `github.com/slskd/slskd` (config, reverse-proxy notes, issues
  #1358/#1372 on share-cache memory), `github.com/mrusse/soularr`
  (`soularr.py`), `github.com/allquiet-hub/Lidarr.Plugin.Slskd`,
  `github.com/TypNull/Tubifarry`, `github.com/hyzr-dev/slusk`,
  `wiki.servarr.com/lidarr/supported`, `Lidarr/Lidarr#444`.
