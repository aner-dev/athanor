#!/usr/bin/env bash
#
# probe-p6-backup-freshness.sh — the behavioural half of the `P6 backup` probe
# in scripts/check-testing-contract.sh. Lane: `live`.
#
# WHAT IT PROVES
#   That volume protection is real for the volumes that are actually enrolled:
#   at least one Longhorn backup exists, inside the declared retention window,
#   for a volume whose RecurringJob group membership a `task: backup` job really
#   targets. Read entirely from cluster objects:
#     - recurringjobs.longhorn.io   which groups a job targets, and its cadence
#     - volumes.longhorn.io         which groups each volume carries
#     - backups.longhorn.io         when each volume's newest Completed backup
#                                   was created
#   It needs NO object-store credential and never touches the bucket: every
#   input is a Kubernetes object, so the probe works in an environment where the
#   S3 key lives only in Longhorn's own secret.
#
#   It also reports, on its own line, the number this probe exists to make
#   visible: volumes whose groups are targeted by NO RecurringJob at all. Today
#   that is the `default` group — every live volume carries
#   `recurring-job-group.longhorn.io/default=enabled`, no job targets `default`,
#   so those volumes have zero backup coverage while looking enrolled.
#   (docs/conventions/longhorn-recurring-jobs.md, step 1 of "how a volume joins
#   a group": PVC labels/annotations do not enroll a volume on this cluster.)
#
# WHAT IT DOES NOT PROVE
#   * That the backup object exists in the bucket, or that it is restorable.
#     A `Backup` CR whose `state=Completed` was synced by Longhorn's backup
#     controller; this probe reads that CR, it does not read
#     `s3://athanor-backups/...`. The README's `P6` row claims "the snapshot
#     landed in the bucket" — that half is NOT proven here, deliberately, since
#     proving it would require the bucket credential this probe refuses to need.
#   * Anything about `task: snapshot` jobs. A local snapshot is not a backup:
#     it dies with the disk (ADR-079 §4). Snapshot-only groups are reported
#     separately and never counted as coverage.
#   * Data integrity, restore RTO, or that the newest backup's contents are
#     complete. Untested backup is a wish (ADR-079 §4).
#
# READ-ONLY, AND NO CLUSTER NO VERDICT
#   No apply, no label, no patch: `get -o json` on three CR kinds. Without a
#   reachable context it exits non-zero naming the missing precondition; the
#   runner decides SKIP by lane (CONFORMANCE_CLUSTER=live), never this script.
#
# FRESHNESS WINDOW
#   The window is derived from the declared schedule, never guessed: for each
#   volume, the cadence of the `task: backup` job that targets its group (7 days
#   for the weekly `0 4 * * 0` norm, 1 day for a daily job, 30 days for a
#   day-of-month job) plus PROBE_P6_GRACE_DAYS (default 1) so a job that fires
#   late in the day is not read as stale. An unrecognised cron falls back to
#   PROBE_P6_DEFAULT_WINDOW_DAYS (default 8 = the weekly norm + 1 day) and says
#   so.
#
# USAGE
#   scripts/lib/probe-p6-backup-freshness.sh
#
# ENVIRONMENT
#   PROBE_LONGHORN_NAMESPACE        Longhorn namespace (default longhorn-system)
#   PROBE_KUBECTL                   kubectl binary (default kubectl)
#   PROBE_REQUEST_TIMEOUT           per-request kubectl timeout (default 30s)
#   PROBE_P6_GRACE_DAYS             grace added to the derived cadence (default 1)
#   PROBE_P6_DEFAULT_WINDOW_DAYS    window for an unrecognised cron (default 8)
#
# EXIT
#   0  PASS   >=1 enrolled volume has a Completed backup inside its window
#   1  FAIL   the claim did not hold (no enrolled backup in the window, or no
#             volume enrolled in a backup group at all)
#   3  usage/environment error (missing tool/data, no kube context)
#
# Read-only: no write beyond a temp dir that is removed on exit. No credential
# and no secret value is read or printed.

set -euo pipefail

NS="${PROBE_LONGHORN_NAMESPACE:-longhorn-system}"
KUBECTL="${PROBE_KUBECTL:-kubectl}"
REQUEST_TIMEOUT="${PROBE_REQUEST_TIMEOUT:-30s}"
GRACE_DAYS="${PROBE_P6_GRACE_DAYS:-1}"
DEFAULT_WINDOW_DAYS="${PROBE_P6_DEFAULT_WINDOW_DAYS:-8}"

err() { printf 'probe-p6-backup-freshness: %s\n' "$*" >&2; }
fail() { printf 'FAIL P6 backup — %s\n' "$*"; exit 1; }

command -v "$KUBECTL" >/dev/null 2>&1 || { err "missing required tool: $KUBECTL"; exit 3; }
command -v python3 >/dev/null 2>&1 || { err "missing required tool: python3"; exit 3; }

CTX="$("$KUBECTL" config current-context 2>/dev/null)" || {
  err "no kube context: 'kubectl config current-context' failed; live lane not reachable"
  exit 3
}
[ -n "$CTX" ] || { err "no kube context: current-context is empty"; exit 3; }

echo "==> probe P6 backup (lane live) — context '${CTX}', namespace ${NS}"

SCRATCH="$(mktemp -d)" || { err "cannot create a temp dir"; exit 3; }
trap 'rm -rf "$SCRATCH"' EXIT

# Three cluster reads, each bounded. A missing CRD/namespace is an environment
# error (nothing to measure), not a probe failure, and it is named as such.
for kind in recurringjobs.longhorn.io volumes.longhorn.io backups.longhorn.io; do
  if ! "$KUBECTL" -n "$NS" get "$kind" -o json --request-timeout="$REQUEST_TIMEOUT" \
      >"$SCRATCH/${kind%%.*}.json" 2>"$SCRATCH/${kind%%.*}.err"; then
    printf 'probe-p6-backup-freshness: cannot read %s in namespace %s (Longhorn not reachable): %s\n' \
      "$kind" "$NS" "$(head -n 1 "$SCRATCH/${kind%%.*}.err" 2>/dev/null || true)" >&2
    exit 3
  fi
done

REPORT="$(python3 - \
  "$SCRATCH/recurringjobs.json" "$SCRATCH/volumes.json" "$SCRATCH/backups.json" \
  "$GRACE_DAYS" "$DEFAULT_WINDOW_DAYS" <<'PY'
import datetime
import json
import sys
import time

jobs_path, volumes_path, backups_path, grace_arg, default_arg = sys.argv[1:6]
grace_days = int(grace_arg)
default_window_days = int(default_arg)
GROUP_PREFIX = "recurring-job-group.longhorn.io/"


def load(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh).get("items", [])


def cron_cadence_days(cron):
    """Return the cadence a 5-field cron implies, or None when unrecognised.

    Only the shapes this repo writes are recognised (docs/conventions/
    longhorn-recurring-jobs.md: `0 3 * * *` daily snapshot, `0 4 * * 0` weekly
    backup). Anything else is reported as unknown rather than guessed.
    """
    fields = (cron or "").split()
    if len(fields) != 5:
        return None
    _, _, dom, _, dow = fields
    if dom == "*" and dow == "*":
        return 1
    if dom == "*" and dow != "*":
        return 7
    if dom != "*" and dow == "*":
        return 30
    return None


# ---- declared jobs: which groups are targeted, by which task ----------------
job_groups = {}   # group -> list of (job name, task, cadence days or None)
for job in load(jobs_path):
    name = job["metadata"]["name"]
    spec = job.get("spec", {})
    task = spec.get("task", "")
    cadence = cron_cadence_days(spec.get("cron", ""))
    for group in spec.get("groups") or []:
        job_groups.setdefault(group, []).append((name, task, cadence))

backup_groups = {g: v for g, v in job_groups.items() if any(t == "backup" for _, t, _ in v)}
snapshot_groups = {g: v for g, v in job_groups.items() if g not in backup_groups}

# ---- volume group memberships ----------------------------------------------
volumes = {}
for vol in load(volumes_path):
    name = vol["metadata"]["name"]
    labels = vol["metadata"].get("labels") or {}
    groups = sorted(
        key[len(GROUP_PREFIX):]
        for key, value in labels.items()
        if key.startswith(GROUP_PREFIX) and value == "enabled"
    )
    volumes[name] = groups

# ---- newest Completed backup per volume ------------------------------------
now = time.time()
newest = {}       # volume -> (epoch, backup name)
incomplete = 0
backup_count = 0
for backup in load(backups_path):
    backup_count += 1
    status = backup.get("status") or {}
    if status.get("state") != "Completed":
        incomplete += 1
        continue
    volume = status.get("volumeName", "")
    stamp = status.get("snapshotCreatedAt") or status.get("backupCreatedAt") or ""
    if not volume or not stamp:
        incomplete += 1
        continue
    try:
        epoch = datetime.datetime.strptime(
            stamp, "%Y-%m-%dT%H:%M:%SZ"
        ).replace(tzinfo=datetime.timezone.utc).timestamp()
    except ValueError:
        incomplete += 1
        continue
    if volume not in newest or epoch > newest[volume][0]:
        newest[volume] = (epoch, backup["metadata"]["name"])


def window_days(group, unknown_groups):
    """Window for a volume's membership: widest declared backup cadence + grace."""
    cadences = []
    for job in backup_groups.get(group, []):
        _, _, cadence = job
        if cadence is None:
            unknown_groups.append(job[0])
        else:
            cadences.append(cadence)
    if not cadences:
        return default_window_days
    return max(cadences) + grace_days


enrolled_backup = []
enrolled_snapshot_only = []
unenrolled = []
unknown_cron = []
rows = []
for name in sorted(volumes):
    groups = volumes[name]
    targeted = [g for g in groups if g in job_groups]
    backup_target = [g for g in groups if g in backup_groups]
    if backup_target:
        windows = [window_days(g, unknown_cron) for g in backup_target]
        window = max(windows)
        hit = newest.get(name)
        age = (now - hit[0]) / 86400.0 if hit else None
        fresh = hit is not None and age <= window
        enrolled_backup.append(name)
        rows.append((name, ",".join(backup_target), age, window, fresh,
                     hit[1] if hit else "-"))
    elif targeted:
        enrolled_snapshot_only.append(name)
    else:
        unenrolled.append((name, ",".join(groups)))

fresh_rows = [r for r in rows if r[4]]
orphan_groups = {}
for name, groups in unenrolled:
    for group in groups.split(",") if groups else [""]:
        orphan_groups[group or "<none>"] = orphan_groups.get(group or "<none>", 0) + 1

print("SUMMARY {volumes} {enrolled} {snapshot_only} {unenrolled} {fresh} "
      "{backups} {incomplete} {unknown_cron}".format(
          volumes=len(volumes),
          enrolled=len(enrolled_backup),
          snapshot_only=len(enrolled_snapshot_only),
          unenrolled=len(unenrolled),
          fresh=len(fresh_rows),
          backups=backup_count,
          incomplete=incomplete,
          unknown_cron=len(set(unknown_cron)),
      ))
print("ENROLLED " + ("; ".join(
    "{name} [{groups}] newest={age} window={window}d fresh={fresh}".format(
        name=row[0], groups=row[1],
        age="none" if row[2] is None else "{:.1f}d".format(row[2]),
        window=row[3], fresh="yes" if row[4] else "NO")
    for row in rows) or "-"))
print("FRESH " + (",".join(row[0] for row in fresh_rows) or "-"))
stale = [(row[2], row[0], row[5]) for row in rows if row[2] is not None]
if stale:
    age, name, backup = max(stale)
    print("NEWEST {age:.1f}d {volume} {backup}".format(age=age, volume=name, backup=backup))
else:
    print("NEWEST - - -")
print("ORPHAN_GROUPS " + (",".join(
    "{}={}".format(group, count) for group, count in sorted(orphan_groups.items())) or "-"))
print("UNENROLLED_NAMES " + (",".join(name for name, _ in unenrolled) or "-"))
print("SNAPSHOT_ONLY " + (",".join(enrolled_snapshot_only) or "-"))
PY
)" || fail "could not compute the backup census from the cluster objects"

field() { printf '%s\n' "$REPORT" | grep -m 1 "^$1 " | cut -d' ' -f2- ; }

SUMMARY="$(field SUMMARY)"
[ -n "$SUMMARY" ] || fail "the census produced no summary line (unparsable cluster objects)"
VOLUMES="$(printf '%s' "$SUMMARY" | cut -d' ' -f1)"
ENROLLED="$(printf '%s' "$SUMMARY" | cut -d' ' -f2)"
SNAPSHOT_ONLY="$(printf '%s' "$SUMMARY" | cut -d' ' -f3)"
UNENROLLED="$(printf '%s' "$SUMMARY" | cut -d' ' -f4)"
FRESH="$(printf '%s' "$SUMMARY" | cut -d' ' -f5)"
BACKUPS="$(printf '%s' "$SUMMARY" | cut -d' ' -f6)"
INCOMPLETE="$(printf '%s' "$SUMMARY" | cut -d' ' -f7)"
UNKNOWN_CRON="$(printf '%s' "$SUMMARY" | cut -d' ' -f8)"
NEWEST_AGE="$(field NEWEST | cut -d' ' -f1)"
NEWEST_VOLUME="$(field NEWEST | cut -d' ' -f2)"
NEWEST_BACKUP="$(field NEWEST | cut -d' ' -f3)"

echo "    volumes in ${NS}: ${VOLUMES}; backups.longhorn.io objects: ${BACKUPS} (${INCOMPLETE} not Completed/unparsable)"
echo "    enrolled in a group a 'backup' RecurringJob targets: ${ENROLLED}"
echo "    enrolled only in groups targeted by 'snapshot' jobs (no backup): ${SNAPSHOT_ONLY}"
[ "$(field ENROLLED)" = "-" ] || printf '        %s\n' "$(field ENROLLED | sed 's/; /;\n        /g')"
echo "    enrolled with a Completed backup inside the derived window: ${FRESH}"
echo "UNENROLLED: ${UNENROLLED} volume(s) sit in no group any RecurringJob targets — zero backup coverage."
echo "    groups of those volumes: $(field ORPHAN_GROUPS)"
echo "    names: $(field UNENROLLED_NAMES)"
[ "$UNKNOWN_CRON" = "0" ] || echo "    NOTE: ${UNKNOWN_CRON} backup job(s) carry an unrecognised cron; their volumes use the ${DEFAULT_WINDOW_DAYS}-day default window."

# ---- precondition: a namespace with no volumes has nothing to measure -------
# A list against a namespace that does not exist returns an empty list rather
# than an error, so "0 volumes" is named as an environment error instead of
# being reported as a backup verdict about a Longhorn plane that is not there.
if [ "$VOLUMES" -eq 0 ]; then
  err "no volumes.longhorn.io objects in namespace ${NS} — Longhorn is not deployed there (precondition, nothing measured)"
  exit 3
fi

# ---- verdict ----------------------------------------------------------------
if [ "$ENROLLED" -eq 0 ]; then
  fail "no volume is enrolled in a group a 'backup' RecurringJob targets (${VOLUMES} volume(s), ${UNENROLLED} unenrolled) — nothing can be fresh"
fi

if [ "$FRESH" -eq 0 ]; then
  fail "0/${ENROLLED} enrolled volume(s) has a Completed backup inside its window (newest backup ${NEWEST_AGE} old: ${NEWEST_BACKUP} on ${NEWEST_VOLUME}; ${BACKUPS} backup object(s) total; ${UNENROLLED} volume(s) unenrolled) — outside the declared retention window"
fi

echo "PASS P6 backup — ${FRESH}/${ENROLLED} enrolled volume(s) hold a Completed backup inside their derived window (${BACKUPS} backup object(s); ${UNENROLLED} volume(s) remain unenrolled and are NOT covered)."
exit 0
