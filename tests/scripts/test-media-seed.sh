#!/usr/bin/env bash
# Test the media:seed public interface: fail-closed writes and explicit dry-run.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
cd "$repo_root"

fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
printf 'fake' >"$fixture/one.cbz"
printf 'fake' >"$fixture/two.CBR"
printf 'skip' >"$fixture/notes.txt"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_exit() {
  local expected="$1" actual="$2" label="$3"
  [ "$actual" -eq "$expected" ] || fail "$label: expected exit $expected, got $actual"
}
run() {
  set +e
  out="$("$@" 2>&1)"
  rc=$?
  set -e
}

# Dry run: exact candidate set, no cluster write.
run mise run media:seed "$fixture" --kind comics --dry-run
assert_exit 0 "$rc" "dry-run"
grep -q 'media:seed: 2 file(s) -> qbittorrent-data:/media/comics' <<<"$out" || fail "dry-run header"
grep -q '^  one.cbz$' <<<"$out" || fail "dry-run lists one.cbz"
grep -q '^  two.CBR$' <<<"$out" || fail "dry-run lists two.CBR"
! grep -q 'notes.txt' <<<"$out" || fail "dry-run included a non-comic file"
grep -q 'media:seed: dry-run, nothing written' <<<"$out" || fail "dry-run footer"

# No --yes: refused, and the fixture is untouched.
run mise run media:seed "$fixture" --kind manga
assert_exit 2 "$rc" "missing --yes"
grep -q 'media:seed: write refused; pass --yes after reviewing the list' <<<"$out" || fail "refusal text"
[ "$(find "$fixture" -type f | wc -l)" -eq 3 ] || fail "refused run mutated the fixture"

# Invalid kind and missing directory are both hard failures.
run mise run media:seed "$fixture" --kind video --dry-run
assert_exit 2 "$rc" "invalid kind"
grep -q 'media:seed: --kind must be comics or manga' <<<"$out" || fail "kind error text"

run mise run media:seed "$fixture/missing" --dry-run
assert_exit 1 "$rc" "missing directory"
grep -q 'media:seed: not a directory' <<<"$out" || fail "directory error text"

echo "media:seed interface tests PASS"
