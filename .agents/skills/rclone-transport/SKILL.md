---
name: rclone-transport
description: >
  Trigger: rclone, transport, mirror a bucket offsite, cloud storage copy,
  migrate data to R2/B2/Storage Box, offsite leg, free-tier destination,
  verify a remote copy, `check --one-way`, exit 9, immutable file modified.
  Operate the offsite transport leg through `scripts/cloud-transport.sh`:
  configure a remote without a config file, mint a key that cannot delete,
  copy into a dated prefix, verify in two rungs, and read a failure. The
  binding rules live in `docs/conventions/cloud-storage-transport.md`.
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
---

# rclone transport

rclone is **transport, never a backup plane** (ADR-082). This skill is the
procedure for moving a lane's *output* to a second provider and proving it
arrived. It never re-decides who owns a workload's bytes.

Split of authority (read the owner, never restate it):

| Question | Home |
| --- | --- |
| Binding rules T1–T12, blast-radius table, byte arithmetic | `docs/conventions/cloud-storage-transport.md` |
| Which lane owns a workload's bytes? | `docs/conventions/backup-lanes.md` |
| Operating Velero/Kopia itself | `.agents/skills/velero-backup/SKILL.md` |
| What this skill answers | how to run a transport leg without a destructive verb |

## Hard rules

- **Never type `rclone` directly.** Every operation goes through
  `scripts/cloud-transport.sh`, which refuses the destructive verbs and injects
  `--ask-password=false` (`--error-on-no-transfer` and `--immutable` on `copy`).
  A bare `rclone copy` works and is still a violation: it has no allowlist.
- **Never print a credential**, never write one to a file, never pass one on a
  command line. Remotes come from environment variables (§1) sourced in the same
  shell that runs the copy.
- **Deleting at a destination is a human action** — a provider lifecycle rule or
  the console. `delete`, `purge`, `sync`, `move`, `cleanup` and `dedupe` are
  refused in code; do not look for a way around the refusal. If a deletion is
  genuinely wanted, say what and where, and let the human run it.
- **`copy` exiting 0 is not proof.** Proof is the pair in §4: a recent
  `check --one-way` and, quarterly or before any deletion,
  `check --one-way --download`.
- **A mirror is not a lane.** Never record a transport copy as a workload's
  backup coverage; the verdict stays with the lane that produced the bytes.

## 1. Configure a remote without a config file in git

rclone reads remote settings from `RCLONE_CONFIG_<NAME>_<KEY>`. The rules that
bite (upstream: <https://rclone.org/docs/#config-file>):

- The remote name is **upper-cased only** — `-` and `.` are *not* converted to
  `_`. A remote called `cloud-exit.r2` needs
  `RCLONE_CONFIG_CLOUD-EXIT.R2_TYPE`, which most shells cannot even export.
  **Use only letters, digits and `_` in a remote name** (`CLOUD_EXIT_R2`).
- `..._TYPE` is required when the remote exists only in the environment.
- The *immediate* backend's options are the only ones settable this way.

```bash
# R2 (Cloudflare) — an S3 remote, region must be auto
export RCLONE_CONFIG_CLOUD_EXIT_R2_TYPE=s3
export RCLONE_CONFIG_CLOUD_EXIT_R2_PROVIDER=Cloudflare
export RCLONE_CONFIG_CLOUD_EXIT_R2_REGION=auto
export RCLONE_CONFIG_CLOUD_EXIT_R2_ACCESS_KEY_ID=...     # from OpenBao, never inline
export RCLONE_CONFIG_CLOUD_EXIT_R2_SECRET_ACCESS_KEY=... # from OpenBao, never inline

# B2 — native backend; delete hides versions unless --b2-hard-delete is set
export RCLONE_CONFIG_CLOUD_EXIT_B2_TYPE=b2
export RCLONE_CONFIG_CLOUD_EXIT_B2_ACCOUNT=...
export RCLONE_CONFIG_CLOUD_EXIT_B2_KEY=...

# Hetzner Storage Box — SFTP on port 23, no S3 endpoint, no server-side copy
export RCLONE_CONFIG_CLOUD_EXIT_BOX_TYPE=sftp
export RCLONE_CONFIG_CLOUD_EXIT_BOX_HOST=...box.example
export RCLONE_CONFIG_CLOUD_EXIT_BOX_PORT=23
export RCLONE_CONFIG_CLOUD_EXIT_BOX_USER=...
```

Never `rclone config` (refused, and interactive). Never commit a
`rclone.conf`. If a run needs a config file, point `CLOUD_TRANSPORT_CONFIG` at a
path outside the repo, and treat that file as material.

## 2. Credential ceremony (a human owns step 1)

1. **Human, at the provider console:** create a scoped key **with write but
   without delete**, or with Object Lock/versioning where the provider offers
   it. This is the only structural append-only control
   (`docs/conventions/cloud-storage-transport.md` §4) — a flag cannot replace it.
2. **Human or an authorized privileged ceremony:** land the pair in OpenBao under
   the External Secrets payload contract, then read it back into one process's
   environment (never through a transcript, never into a file).
3. **Agent:** export the three `RCLONE_CONFIG_…` values from that same process,
   run the copy, and shred the environment with the shell.

Record the key's scope (`read+write`, no delete) in the run record. A key whose
scope nobody checked is a key that can delete.

## 3. What the wrapper will run

`bash scripts/cloud-transport.sh <verb> [args…]` — allowlist only:

| Verb | Use |
| --- | --- |
| `copy` | the transfer itself; adds and (with `--immutable`) refuses to modify |
| `check` | compare source and destination (§4) |
| `lsjson` `/` `lsf` | listings, machine-readable / filenames only |
| `size` | object count and total bytes at a prefix |
| `hashsum` | hashes for an ad-hoc comparison |
| `about` | provider quota and usage |
| `version` | the rclone build actually installed (cited as v1.76.0 today) |
| `listremotes` | which remotes the environment actually configured |

Anything else exits **64** and names the refused verb. `--help` prints the
allowlist. Optional caps read from the environment:
`CLOUD_TRANSPORT_MAX_TRANSFER`, `CLOUD_TRANSPORT_BWLIMIT`,
`CLOUD_TRANSPORT_TRANSFERS`, `CLOUD_TRANSPORT_CONFIG`.

```bash
# one dated prefix per run; never a mutable mirror
prefix="$(date -u +%Y-%m-%d)"
bash scripts/cloud-transport.sh copy \
  "src_repo:bucket/lane/" "cloud_exit_r2:bucket/lane/${prefix}/"
```

Destination layout and the `S × (N + 1)` arithmetic that decides whether the
prefix fits the free tier: `docs/conventions/cloud-storage-transport.md` §5.

Values on the transfer verb (automatic, do not add by hand): `--immutable`,
`--error-on-no-transfer`. `--ask-password=false` is on every verb.

## 4. The verification ladder

Two rungs, and only the second one reads remote bytes.

| Rung | Command | Cadence | What it proves |
| --- | --- | --- | --- |
| 1 — hash only | `bash scripts/cloud-transport.sh check --one-way <src> <dst>` | weekly | Source files exist at the destination with matching hashes. `--one-way` ignores extra destination files ("only check that files in the source match the files in the destination"), which is why it is safe against a dated prefix that also holds older runs |
| 2 — read back | `bash scripts/cloud-transport.sh check --one-way --download <src> <dst>` | quarterly, and **before any deletion** | The provider returns the same bytes it accepted ("download the data from both remotes and check them against each other on the fly"). This is the only rung that catches bit rot or a provider-side mangling |

Rung 1 is cheap enough to schedule; rung 2 is expensive and therefore
event-driven. Reporting rung 1 as "verified" is a coverage lie — say which rung
ran.

Freshness rule: the leg is healthy only while **both** a `copy` and a rung-1
`check` succeeded within 7 days, and a missing line is a failure, not "probably
fine".

## 5. Failure fingerprints

| Symptom | Meaning | Action |
| --- | --- | --- |
| exit **9** (`--error-on-no-transfer`) | Nothing was transferred. Source path mistyped, source empty, or every file already identical at the destination | Read the source path first. Exit 9 is the anti-false-clean control: without it this run exits **0** |
| exit **7** | Fatal error; rclone stopped | Read the log above the exit; fix the cause, do not retry blindly |
| `Source and destination exist but do not match: immutable file modified` | An existing destination object differs from the source while `--immutable` was set — upstream corruption, or a source path that resolved somewhere unexpected | Investigate the source. Never "fix" it by deleting the destination object: that is a delete, and T11 refuses it |
| exit **3** / **4** | Directory / file not found at a path | The remote is configured but the path is wrong; do not delete anything to "fix" it |
| exit **5** / **6** | Transient / less serious per-object errors | Retry once with the same command; if it persists, read the per-object lines |
| exit **64** | The wrapper refused the verb before rclone ran | Expected for a destructive verb; it is not a bug to route around |
| exit **2** | Syntax/usage error in the rclone arguments | `--help` or the upstream page for the verb |

Exit-code meanings come from rclone's own list
(<https://rclone.org/docs/#exit-code>): `0` success, `1` uncategorised, `2`
syntax, `3` dir not found, `4` file not found, `5` temporary, `6` less serious,
`7` fatal, `8` transfer limit, `9` no files transferred (only with
`--error-on-no-transfer`), `10` duration limit.

## 6. Never do this

Refused by the wrapper (exit 64), and a policy violation if reached any other
way:

- **Verbs:** `sync` (deletes destination extras), `delete`, `purge`, `move`,
  `moveto`, `deletefile`, `rmdir`/`rmdirs`, `copyto`, `copyurl`, `bisync`,
  `cleanup`, `dedupe`, `backend`, `mount`, `serve`, `ncdu`, `touch`, `settier`,
  `config`, `selfupdate`, `link`, `test`, `rc`/`rcd`, `obscure`, `authorize`,
  `archive`.
- **Flags:** the delete family (`--delete-excluded`, `--delete-before`,
  `--delete-during`, `--delete-after`) and any tool flag that implies deletion
  in the name — including fronting a tool whose own `--auto-delete` option does
  the deleting for it. (Note: `--auto-delete` is *not* a global rclone flag in
  v1.76/v1.77; the phrase means "whatever flag this tool offers that deletes".)
- **Shapes:** a mutable `…/current` destination as the only copy; a config file
  committed to git; a credential in argv or in a transcript; deleting at a
  destination to make a check green; declaring a workload "covered" because a
  mirror exists.

## Evidence to return

Per operation: the verb and both paths, the destination prefix, the exit code
(and `9`/`64` named as such when they appear), which verification rung ran and
its date, the `size` before and after when it is a first run, and the rule from
`docs/conventions/cloud-storage-transport.md` that applies. Never report
"copied" from `copy`'s exit 0 alone.

## References

- `docs/conventions/cloud-storage-transport.md` — T1–T12, blast radius, byte
  arithmetic, backend matrix
- `docs/conventions/backup-lanes.md` — the lanes and R2, which a mirror never
  satisfies
- `scripts/cloud-transport.sh` — the allowlist and mandatory flags (the SSOT)
- `tests/scripts/test-cloud-transport.sh` — offline invariants that keep the
  wrapper honest
- Upstream: <https://rclone.org/docs/> (<https://rclone.org/docs/#immutable>),
  <https://rclone.org/commands/rclone_check/>,
  <https://rclone.org/commands/rclone_copy/>
