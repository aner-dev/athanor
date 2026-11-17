# Torrent provider criteria — the filter every provider must pass

Status: Active (2026-11-10). Audience: **any agent guiding the operator to pick
a torrent provider**, and the operator himself.

This document is the decision filter, not a list of endorsed trackers. It exists
because "which tracker is best" is the wrong question: the right one is "what
does this provider cost *me*" — in disk, in seeding obligation, in domain
churn, in account risk, in money. An agent applies this filter and presents
candidates; **it never ticks a row for the operator**.

Terminology used here is defined in `docs/conventions/ubiquitous-language.md`
(`torrent-provider`, `tracker`, `indexer`, `coverage-gap`, `domain-surface`,
`seed-obligation`) — read those entries before using the words.

## Scope and current focus

- **In scope:** BitTorrent sources that Prowlarr can query (public, semi-private
  and private trackers).
- **Out of scope, named so nobody confuses them:** Usenet indexers/providers
  (different protocol, needs SABnzbd/NZBGet, genuinely paid), streaming rip
  tools (Deezer/Qobuz/Spotify downloaders — not Prowlarr indexers at all), and
  Soulseek (Prowlarr has no Soulseek client; verified: no definition exists).
- **Current focus (operator, 2026-11-10): music-first** — classical FLAC for
  Navidrome. Movies and anime stay in scope but secondary. This supersedes the
  earlier movies-first framing for *provider selection*; it does not change the
  already-shipped Prowlarr workload, which is source-agnostic.

## The firewall — five gates, in this order

A provider is admitted only if it passes **all five**. Stop at the first failure
and record why; a rejected candidate stays on the record so it is not
re-proposed every session.

| Gate | Question | How to answer it (evidence, not opinion) |
|---|---|---|
| **G1 — Binding exists** | Does a Prowlarr indexer definition exist for it today? | Look it up in `github.com/Prowlarr/Indexers/definitions/v11/*.yml` or the native C# set under `Prowlarr/src/NzbDrone.Core/Indexers/Definitions/`. No file **and** no history → cannot be added, full stop. Prowlarr expresses removal by deleting the file. |
| **G2 — Binding is alive** | Was that definition touched in the last ~12 months, and does it work without new infrastructure? | Last-commit date on the definition file. If the site bot-checks (Cloudflare/403), it needs FlareSolverr or a proxy — admissible **only** if the operator accepts that extra moving part. |
| **G3 — Seed obligation is satisfiable** | Can you keep this membership with the disk you actually have and no seedbox? | Read the tracker's own rules page: minimum ratio, HnR window, minimum seed time, freeleech share, bonus points, whether partial seeding is allowed. A regime you cannot satisfy is a future ban, not a membership. |
| **G4 — It closes a named coverage-gap** | Name the release or artefact you cannot get today and this provider gets you. | The name must be concrete ("the Kleiber 1975 Beethoven 7th in 24/96"), not a category ("more music"). No name → no admission. |
| **G5 — Domains are enumerable** | Can every active domain be written into the CNP as `toFQDNs`? | Count the `links:` in the definition. If a domain set rotates non-enumerably, it needs a documented per-provider exception — never a world lane (`odd/tasks/prowlarr.md` S8). |

G5 is what keeps the security policy honest: each admitted provider adds its
whole `links:` list to the enumerated egress rule and to the maintenance burden
when domains rotate.

## Scoring — only after the gates

Rank the survivors on three axes, in this priority. Do not average them; a
provider that loses on the first axis cannot be rescued by the third.

1. **Coverage value** — does it close the G4 gap better than anything already
   admitted? Overlap with an admitted provider is negative value.
2. **Seed obligation / disk fit** — the cheapest monthly discipline wins. With
   a home line and a shared disk, freeleech-dominant beats big-catalogue-with-
   strict-ratio.
3. **Operational cost** — definition freshness, bot-checks, domain surface size,
   and IP coherence (see below).

**The IP-coherence check nobody runs:** Prowlarr is *not* behind the VPN
tunnel (it runs in `media` with direct egress); qBittorrent announces through
gluetun. So Prowlarr's searches hit the tracker from the home IP while
downloads come from the VPN. On private trackers that mismatch can look like
account sharing. Before admission, the agent asks: does the tracker allow a
proxy/VPN on the browse side, and does the operator accept the exposure?

## Portfolio shapes

Providers are admitted **as a set**, not as a leaderboard. Target shapes:

### Music-first (classical FLAC → Navidrome) — current focus

- **1 classical/lossless anchor.** The realistic public option is RuTracker
  (semi-private; open registration; stated ratio > 0.3 with a stay-on-torrent
  rule; dedicated classical section). Private lossless trackers (Redacted,
  Orpheus, DICMusic, LosslessClub) are interview/invite economies whose rules
  are member-only — an agent **cannot** verify their thresholds from outside,
  so it must not present them as "easy": it presents them as "requires an
  invitation you must already hold".
- **0–1 public archive.** Internet Archive carries public-domain classical in
  FLAC (78rpm collection: ~220k FLAC items; `unlockedrecordings`: ~23k) and is
  free of ratio obligations entirely.
- **0 private, unless the operator already holds an account.** Paying VIP to
  skip ratio (see money reference) is a legitimate option *only* when the disk
  genuinely cannot sustain the obligation — not as a default.

### Movies (secondary)

- 1 catalogue anchor (1080p/2160p, broad catalogue) + 1 small-encode anchor for
  volume. An HD-tracker-class private provider is a mismatch for the current
  disk budget: its economy expects large permanent seeding, and the release
  classes it specialises in (remux) are the ones the budget cannot hold.

### Anime (secondary)

- Nyaa is the anchor (the anime quality-profile guidance states the vast
  majority of releases are found there). AnimeTosho is optional and adds a
  second host (`feed.animetosho.net`) that is **not** in its `links:` list.

**Cap the set.** Every indexer costs a query per search fan-out, a `links:`
surface in the CNP, and a maintenance commit when domains rotate. The default
answer to a new provider is **no**; it changes only when G4 has a name.

## Money / finance reference

The point of this table is to make explicit that most of the cost of torrent
providers is **not money** — it is seeding discipline, disk, and upkeep. Money
enters in five shapes, and only the first two are the tracker's own:

| Cost shape | What it buys | Order of magnitude (evidence) | Admit when |
|---|---|---|---|
| **Free membership** | The normal case: invite/application/open signup + ratio | 0 | Always preferred |
| **Donation / VIP** | Immunity from the ratio auto-ban, invites, upload credit | TorrentLeech VIP documented as "immunity to the auto-ban because of low ratio"; TL ratio threshold 0.4 after 6 GB downloaded (tracker wiki) | Only if G3 fails structurally and G4 is strong |
| **Paid entry** | Immediate access without invite hunting | IPTorrents: "one-time $10 USD contribution" incl. 1 month VIP + 2 invites (tracker signup page) | Rarely — an open-signup period is free |
| **Seedbox rental** | Upload capacity you don't have at home | ~£12–23/month (user-reported, not a vendor quote — verify before budgeting) | Almost never on a single home node; it outsources your disk problem |
| **Usenet** (out of scope) | No ratio at all | Indexer subscription + provider block/monthly | Only if a slice adopts Usenet as a protocol |

Rules that bind this table:

- **Never buy invites from third parties.** Sold invites come from compromised
  accounts; the tracker detects it and bans the buyer. Only official channels.
- **VPN is pending selection** (foundation constraint 5) and has its own rule:
  per-provider price verification with a fresh source check immediately before
  buying, one month first, extend only if the queue justifies it — never a
  year upfront (`odd/tasks/arr-stack-first-deployment.md:108`). The VPN is
  torrent-plane infrastructure, not a provider cost.
- **Money never substitutes for a disk measurement.** Paying VIP to download
  330 GB of 24/192 onto a partition that cannot hold it just makes the failure
  faster and paid.
- Any spend above 0 gets recorded in the ODD feature document with the reason,
  so it is a decision and not an accident.

## Disk math — worked example (50 classical works × 3 h)

Sizing inputs, measured not assumed: physical disk Verbatim Vi3000 1 TB,
953.9 GB usable (`docs/guides/hardware-inventory.md:16`); the Longhorn backing
partition is `/home` = 810 GB (`docs/adr/012-longhorn-storage-bind-mount.md:10`).
The "290 GiB available" figure quoted in older notes is a *snapshot*
(`apps/media/qbittorrent/base/storage/pvc-data.yaml:24-25`: 810 G total, 480 G used at
that time), not a ceiling — always re-measure:

```sh
df -h /home                 # the partition Longhorn backs onto
kubectl get pvc -A          # what the cluster already claims
```

FLAC bitrate → size per hour of music (44.1 kHz/16-bit ≈ 800 kbps; 24/96
≈ 2400 kbps; 24/192 ≈ 4600 kbps; DSD64 ≈ 5600 kbps):

| Quality | GB per hour | 150 h (50 × 3 h) |
|---|---|---|
| 16/44.1 (CD-quality rip) | ≈ 0.35 | **≈ 53 GB** |
| 24/96 (hi-res) | ≈ 1.1 | **≈ 165 GB** |
| 24/192 | ≈ 2.1 | **≈ 320 GB** |
| DSD64 | ≈ 2.5 | **≈ 380 GB** |

Planning number for a classical library that mixes CD-quality reissues with
hi-res: **≈ 100 GB** (60/40 mix). Add headroom for: Longhorn snapshots of that
volume (deltas, not full copies, but they are not free), transient duplicates
during quality upgrades, and album art. **Verdict: the music focus is not a
disk problem** — it fits with room to spare. Remux video is the class that
actually strains the partition.

## How an agent uses this document

1. **Ask for the gap first** (G4). No name, no table — a candidate list without
   a named gap is shopping, not engineering.
2. Run G1–G5 in order against primary sources: the Prowlarr definition files for
   G1/G2/G5, the tracker's own rules page for G3. If a tracker's rules are
   member-only, write "not verifiable without an account" and let the operator
   supply the fact — never fill it with blog/forum claims.
3. Present a **candidate table** with columns `provider | class | domains from
   definitions (verbatim) | evidence note`, and let the operator tick.
4. Derive egress only from ticked rows, only `toFQDNs`, never a world lane
   (`odd/tasks/prowlarr.md` S8).
5. Record the decision (admitted, rejected, and why) in the ODD feature document
   so a later session does not re-litigate it.

## Evidence base for this document

- Prowlarr definition files — the only sanctioned source of domains.
- Tracker rules pages — the only sanctioned source of seed obligations; several
  are member-only, which is itself a fact to report.
- TRaSH Guides — **no indexer-selection page exists**; its `Prowlarr/` section
  is four operational pages (landing, FlareSolverr, limited API, proxy), and its
  only selection-adjacent statement is inside the anime quality profile.
- Worked candidate table: `odd/prowlarr/handoff/t3-indexer-candidates.md`.
