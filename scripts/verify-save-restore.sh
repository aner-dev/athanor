#!/usr/bin/env bash
# verify-save-restore.sh — synthetic backup -> mutate -> restore proof for the
# save/BIOS/prefix contract (T3). It never reads a real home, prefix, bucket or
# cluster: every declared path is resolved under --fixture-root/home and every
# backup is written under --fixture-root/vault/athanor-vault.
set -euo pipefail

PROG="verify-save-restore"
MARKER="RESTORE-PROBE-BYTES"

usage() {
  printf 'Usage: %s --config <toml> --fixture-root <dir> [--appid <id>]\n' "$0" >&2
}

fail() {
  printf '%s: FAIL: %s\n' "$PROG" "$1" >&2
  exit 1
}

cfg=""
fixture=""
appid_override=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --config)
      [ "$#" -ge 2 ] || { usage; exit 1; }
      cfg="$2"; shift 2 ;;
    --fixture-root)
      [ "$#" -ge 2 ] || { usage; exit 1; }
      fixture="$2"; shift 2 ;;
    --appid)
      [ "$#" -ge 2 ] || { usage; exit 1; }
      appid_override="$2"; shift 2 ;;
    -h | --help)
      usage
      exit 0 ;;
    *)
      printf '%s: FAIL: unknown argument %s\n' "$PROG" "$1" >&2
      usage
      exit 1 ;;
  esac
done

[ -n "$cfg" ] && [ -n "$fixture" ] || { usage; exit 1; }
[ -f "$cfg" ] || fail "config not found: $cfg"
[ -d "$fixture" ] || fail "fixture root not found: $fixture"
command -v python3 >/dev/null 2>&1 || fail "python3 with tomllib is required"

FIXTURE="$(cd "$fixture" && pwd -P)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PLAN="$TMP/plan.tsv"

# Validate everything before the first write: TOML schema, destination lane,
# media/games denial and fixture containment. Python only emits a plan.
if ! python3 - "$cfg" "$appid_override" >"$PLAN" <<'PY'
import os
import re
import sys
import tomllib

PROG = "verify-save-restore"

def die(message):
    sys.stderr.write(f"{PROG}: FAIL: {message}\n")
    sys.exit(1)

def under_media_games(value):
    parts = value.replace("\\", "/").split("/")
    return any(
        parts[i].lower() == "media" and parts[i + 1].lower() == "games"
        for i in range(len(parts) - 1)
    )

try:
    with open(sys.argv[1], "rb") as handle:
        data = tomllib.load(handle)
except Exception as exc:
    die(f"cannot parse config: {exc}")

if data.get("schema") != 1:
    die("config schema must be 1")

destination = data.get("destination")
if destination != "athanor-vault":
    die(f"config destination must be athanor-vault (got {destination})")

appid = str(sys.argv[2] or data.get("appid", ""))
if not re.fullmatch(r"[A-Za-z0-9_-]+", appid):
    die("appid must contain only letters, digits, '-' and '_'")

sources = data.get("sources")
if not isinstance(sources, list) or not sources:
    die("config must declare at least one source")

print(f"APPID\t{appid}")
print(f"DESTINATION\t{destination}")

families = []
for source in sources:
    if not isinstance(source, dict):
        die("each source must be a table")
    sid = str(source.get("id", ""))
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", sid):
        die(f"invalid source id: {sid}")
    family = str(source.get("family", ""))
    if family not in ("retro", "pc"):
        die(f"source '{sid}' family must be retro or pc (got {family})")
    families.append(family)
    engine = str(source.get("engine", ""))
    if not engine:
        die(f"source '{sid}' engine is required")

    raw_path = str(source.get("path", ""))
    if not raw_path:
        die(f"source '{sid}' path is required")
    if under_media_games(raw_path):
        die(f"source '{sid}' path points under media/games")
    if raw_path.startswith("/") or ".." in raw_path.replace("\\", "/").split("/"):
        die(f"source '{sid}' path must be relative to fixture root")
    if not (raw_path == "~" or raw_path.startswith("~/")):
        die(f"source '{sid}' path must start with ~ (fixture home)")
    relative = "home/" + raw_path[2:] if raw_path.startswith("~/") else "home"
    relative = relative.replace("<appid>", appid).strip("/")
    if under_media_games(relative):
        die(f"source '{sid}' path points under media/games")

    source_destination = str(source.get("destination", ""))
    if source_destination != "athanor-vault":
        die(f"source '{sid}' destination must be athanor-vault (got {source_destination})")

    files = source.get("files")
    if not isinstance(files, list) or not files:
        die(f"source '{sid}' files must be a non-empty list")
    clean_files = []
    for value in files:
        rel_file = str(value)
        if under_media_games(rel_file):
            die(f"source '{sid}' file '{rel_file}' points under media/games")
        if (
            rel_file.startswith("/")
            or ".." in rel_file.replace("\\", "/").split("/")
            or not rel_file
        ):
            die(f"source '{sid}' file '{rel_file}' must be relative to source path")
        clean_files.append(rel_file)

    print(f"SOURCE\t{sid}\t{family}\t{engine}\t{relative}\t{len(clean_files)}")
    for rel_file in clean_files:
        print(f"FILE\t{relative}\t{rel_file}")

if "retro" not in families or "pc" not in families:
    die("config must declare at least one retro source and one pc source")
PY
then
  exit 1
fi

[ ! -e "$FIXTURE/home" ] || fail "fixture home already exists: $FIXTURE/home"
[ ! -e "$FIXTURE/vault" ] || fail "fixture vault already exists: $FIXTURE/vault"

mapfile -t PLAN_LINES <"$PLAN"
[ "${#PLAN_LINES[@]}" -ge 2 ] || fail "empty plan"
[[ "${PLAN_LINES[0]}" == APPID$'\t'* ]] || fail "malformed plan: appid"
[[ "${PLAN_LINES[1]}" == DESTINATION$'\t'* ]] || fail "malformed plan: destination"
appid="${PLAN_LINES[0]#$'APPID\t'}"
destination="${PLAN_LINES[1]#$'DESTINATION\t'}"
[ "$destination" = "athanor-vault" ] || fail "destination must be athanor-vault"

declare -a ids=() families=() engines=() roots=() counts=() files_by_source=()
idx=2
while [ "$idx" -lt "${#PLAN_LINES[@]}" ]; do
  line="${PLAN_LINES[$idx]}"
  [[ "$line" == SOURCE$'\t'* ]] || fail "malformed plan: source"
  IFS=$'\t' read -r tag sid family engine root count <<<"$line"
  idx=$((idx + 1))

  joined=""
  for ((n = 0; n < count; n++)); do
    [ "$idx" -lt "${#PLAN_LINES[@]}" ] || fail "malformed plan: short file list"
    fline="${PLAN_LINES[$idx]}"
    [[ "$fline" == FILE$'\t'* ]] || fail "malformed plan: file"
    IFS=$'\t' read -r ftag froot frel <<<"$fline"
    [ "$ftag" = "FILE" ] || fail "malformed plan: file tag"
    [ "$froot" = "$root" ] || fail "malformed plan: file root"
    joined+="${frel}"$'\n'
    idx=$((idx + 1))
  done

  ids+=("$sid")
  families+=("$family")
  engines+=("$engine")
  roots+=("$root")
  counts+=("$count")
  files_by_source+=("$joined")
done

[ "${#ids[@]}" -gt 0 ] || fail "no sources in plan"
printf '%s: config=schema1 destination=%s appid=%s\n' "$PROG" "$destination" "$appid"

# 1. Seed synthetic bytes and back them up into the logical vault lane.
mkdir -p "$FIXTURE/home" "$FIXTURE/vault/$destination"
total_files=0
for i in "${!ids[@]}"; do
  src="$FIXTURE/${roots[$i]}"
  vault="$FIXTURE/vault/$destination/${ids[$i]}"
  mkdir -p "$src" "$vault"
  : >"$vault/manifest.sha256"
  while IFS= read -r rel_file; do
    [ -n "$rel_file" ] || continue
    mkdir -p "$src/$(dirname "$rel_file")" "$vault/$(dirname "$rel_file")"
    printf 'synthetic:%s:%s\n' "${ids[$i]}" "$rel_file" >"$src/$rel_file"
    cp "$src/$rel_file" "$vault/$rel_file"
    (cd "$src" && sha256sum "$rel_file") >>"$vault/manifest.sha256"
    total_files=$((total_files + 1))
  done <<<"${files_by_source[$i]}"
  printf '%s: backup %s family=%s files=%s destination=%s\n' \
    "$PROG" "${ids[$i]}" "${families[$i]}" "${counts[$i]}" "$destination"
done

# 2. Mutate every backed-up byte stream; cmp proves the mutation landed.
mutated_files=0
for i in "${!ids[@]}"; do
  src="$FIXTURE/${roots[$i]}"
  vault="$FIXTURE/vault/$destination/${ids[$i]}"
  while IFS= read -r rel_file; do
    [ -n "$rel_file" ] || continue
    printf '%s\n' "$MARKER" >>"$src/$rel_file"
    if cmp -s "$src/$rel_file" "$vault/$rel_file"; then
      fail "mutation did not change ${ids[$i]}/$rel_file"
    fi
    mutated_files=$((mutated_files + 1))
  done <<<"${files_by_source[$i]}"
done
printf '%s: mutation marker=%s files=%s\n' "$PROG" "$MARKER" "$mutated_files"

# 3. Restore from the vault and prove byte identity by cmp and manifest hash.
restored_files=0
for i in "${!ids[@]}"; do
  src="$FIXTURE/${roots[$i]}"
  vault="$FIXTURE/vault/$destination/${ids[$i]}"
  ok_files=0
  while IFS= read -r rel_file; do
    [ -n "$rel_file" ] || continue
    cp "$vault/$rel_file" "$src/$rel_file"
    if cmp -s "$src/$rel_file" "$vault/$rel_file"; then
      ok_files=$((ok_files + 1))
    else
      fail "restore mismatch in ${ids[$i]}/$rel_file"
    fi
  done <<<"${files_by_source[$i]}"
  (cd "$src" && sha256sum -c --status "$vault/manifest.sha256") ||
    fail "manifest verification failed for ${ids[$i]}"
  [ "$ok_files" -eq "${counts[$i]}" ] || fail "restore count mismatch for ${ids[$i]}"
  printf '%s: restore %s family=%s files=%s/%s byte-identical\n' \
    "$PROG" "${ids[$i]}" "${families[$i]}" "$ok_files" "${counts[$i]}"
  restored_files=$((restored_files + ok_files))
done

printf 'PASS: %s/%s sources, %s/%s files byte-identical after synthetic mutation; no title admitted, no space released\n' \
  "${#ids[@]}" "${#ids[@]}" "$restored_files" "$total_files"
