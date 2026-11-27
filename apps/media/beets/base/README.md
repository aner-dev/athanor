# Beets — suspended tag-writer (media family, L3b)

A **manual toolbox**, not a workload: a `batch/v1` CronJob that is
`suspend: true` on a schedule of 31 February (never fires). It exists so the
tag-enrichment step of the import procedure is declared in GitOps instead of
living in someone's `podman run` history.

## The seed-safety rule (why this never runs on its own)

Retagging a file rewrites it, and qBittorrent is hashing that same inode to
verify/serve the torrent. Tag a file that is still seeding and the swarm
re-verifies a file whose bytes no longer match: the seed dies, the torrent is
burnt, and the ratio is gone.

So the precondition is a human judgment, per release:

- run it **only after the torrent finished seeding** (or on files that are no
  longer seeding at all: manual imports, Bandcamp/slskd acquisitions that never
  touched the swarm, already-dead torrents);
- never while a torrent for that album is active in qBittorrent.

A scheduler cannot know per-torrent seed state, which is why there is no cron
(S10 rejected the nightly outright) and why `suspend: true` and the
never-firing schedule are both present: even a mistaken un-suspend plus a
correct cron expression has nothing to fire on.

## What it may never do

- **Never move, copy, link or rename.** `import.move: no`, `import.copy: no`,
  `import.link: no` in `base/config.yaml`, plus `-C` on the command line. The
  job tags files where they are.
- **Lidarr is the only renamer.** Lidarr tracks its library by absolute path
  (`lidarr.db`, no content hash), so a relocation by any other process orphans
  the library entry permanently. Beets owns tags (`work`, `mb_workid`,
  `movement` via the `parentwork` plugin and MusicBrainz lookups); Lidarr owns
  paths.

## Running it

```sh
mise run beets:run           # creates a Job from the suspended CronJob
kubectl -n media get jobs    # beets-manual-<timestamp>
kubectl -n media attach -it job/beets-manual-<timestamp>   # answer the prompts
kubectl -n media logs -f job/beets-manual-<timestamp>
```

The pod has `stdin: true` + `tty: true` because the album-level Accept prompt
*is* the product: a classical release is a per-release decision, and a guessing
cron writes wrong work IDs at scale — worse than no tags, because Navidrome's
grouping then lies confidently. An unattached run reads EOF and beets **skips**
instead of guessing.

Scope defaults to the whole library (`/data/media/music`); beets skips what is
already in its db, so repeat runs are cheap. To put the safe subset first,
override the scope on a one-off job:

```sh
mise run beets:run --scope '/data/media/music/<Artist>/<Album>'
```

State (library db, state pickle) lives at `/data/media/.beets` **inside the
`qbittorrent-data` claim** — this workload creates no PVC. The claim is mounted
once at `/data` with no `subPath` (subPath returns `EXDEV` on `link(2)`), same
shape as the rest of the family.

Network: egress to `musicbrainz.org` and `coverartarchive.org` on 443 only, no
ingress (`base/networking/cnp.yaml`).
