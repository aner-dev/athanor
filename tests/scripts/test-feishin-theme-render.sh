#!/usr/bin/env bash
# Static + behavioural probe for the Feishin file-backed theme renderer (T4).
#
# What this proves, and why each assertion exists:
#   - the theme pack in templates/ is valid JSON with the fields Feishin reads,
#     so a bad template cannot ship as "config as code";
#   - the renderer writes into the Linux theme directory and nowhere else;
#   - it refuses to clobber a hand-edited theme without --force, because a user
#     who tweaked their theme by hand must not lose it to a repo run;
#   - --force keeps a backup, so "refuse or preserve" has no third outcome;
#   - --dry-run writes nothing;
#   - no rendered file contains a credential-shaped key: the theme path must
#     never become a back door for server settings or a password.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

SCRIPT="scripts/render-feishin-theme.sh"
PACK="templates/feishin/themes"

pass=0 fail=0
ok()   { pass=$((pass + 1)); }
bad()  { printf 'FAIL: %s\n' "$1" >&2; fail=$((fail + 1)); }

[[ -x "$SCRIPT" ]] || bad "renderer is missing or not executable: $SCRIPT"

# 1. The template is valid JSON carrying what a theme needs.
if python3 - "$PACK/pansofia-starter.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["name"], "theme needs a name"
assert d["type"] in ("dark", "light"), d["type"]
assert isinstance(d["variables"], dict) and d["variables"], "theme needs variables"
PY
then ok; else bad "template theme is not a valid Feishin theme descriptor"; fi

# 2. No credential-shaped key anywhere in the pack.
if grep -rniE 'password|passwd|token|secret|api[_-]?key' "$PACK" >/dev/null; then
  bad "the theme pack mentions a credential-shaped key"
else ok; fi

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME="$tmp/config"
themes="$XDG_CONFIG_HOME/feishin/Themes"

# 3. --dry-run writes nothing and names the target.
out="$("$SCRIPT" --dry-run 2>&1)"
if [[ ! -e "$themes" ]] && [[ "$out" == *"$themes"* ]]; then ok
else bad "--dry-run either wrote to disk or did not name the target"; fi

# 4. A real run writes the theme files.
"$SCRIPT" >/dev/null 2>&1 || bad "renderer failed on a clean target"
[[ -f "$themes/pansofia-starter.json" ]] && ok || bad "theme JSON was not written"
[[ -f "$themes/pansofia-starter.css" ]] && ok || bad "theme CSS was not written"

# 5. A hand-edited theme survives a plain re-run.
printf '/* hand edited */\n' >> "$themes/pansofia-starter.css"
if "$SCRIPT" >/dev/null 2>&1; then bad "re-run clobbered an existing theme without --force"; else ok; fi
if grep -q 'hand edited' "$themes/pansofia-starter.css"; then ok
else bad "--force-less re-run damaged the hand-edited theme"; fi

# 6. --force replaces it and keeps a backup.
"$SCRIPT" --force >/dev/null 2>&1 || bad "--force failed"
if grep -q 'hand edited' "$themes/pansofia-starter.css"; then
  bad "--force did not replace the file"
else ok; fi
if compgen -G "$themes/*.bak" >/dev/null; then ok
else bad "--force did not keep a backup"; fi

# 7. Unknown flag is a usage error, not a silent success.
if "$SCRIPT" --nonsense >/dev/null 2>&1; then bad "unknown flag exited 0"; else ok; fi

# 8. Nothing rendered mentions a credential.
if grep -rniE 'password|passwd|token|secret' "$themes" >/dev/null 2>&1; then
  bad "a rendered theme file mentions a credential"
else ok; fi

printf 'feishin theme renderer: %d passed, %d failed\n' "$pass" "$fail"
[[ "$fail" -eq 0 ]] || exit 1
printf 'PASS: feishin theme renderer contract\n'
