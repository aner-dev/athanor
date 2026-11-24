#!/usr/bin/env bash
# test-navidrome-client-password-static.sh — regression probe for the Navidrome
# Subsonic client-password GitOps path declared in ODD L12.
#
# Convention: `mise exec -- bash tests/scripts/test-navidrome-client-password-static.sh`
# (or plain `bash tests/scripts/test-navidrome-client-password-static.sh`).
#
# Offline by construction: reads only the named manifests, the ODD log and,
# when present, the two /tmp contract artifacts. It never calls a cluster, a
# vault, a network endpoint or any secret file referenced by the map — those
# paths are validated as TEXT only. A green run is NOT live proof: the CronJob
# is deliberately `suspend: true` and the ODD says it was declared but not
# applied. Applying it and verifying the password remain human-gated,
# cluster-visible close-out items.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CRONJOB="$REPO_ROOT/apps/media/navidrome/base/provisioning/cronjob-client-password.yaml"
EXTERNAL_SECRET="$REPO_ROOT/apps/media/navidrome/base/provisioning/external-secret-client.yaml"
ODD_LOG="$REPO_ROOT/odd/tasks/navidrome-deployment.md"
PROPOSAL="/tmp/navidrome-admin-contract.yaml"
MAP="/tmp/navidrome-admin.map"

SB="$(mktemp -d)" || { echo "probe: mktemp sandbox unusable" >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT

PASSED=0
FAILED=0
pass() { PASSED=$((PASSED + 1)); printf 'PASS  %s\n' "$1"; }
fail() { FAILED=$((FAILED + 1)); printf 'FAIL  %s — %s\n' "$1" "$2"; }

has_literal() {
  # has_literal <label> <file> <fixed-string>
  if [ ! -f "$2" ]; then
    fail "$1" "file missing: $2"
  elif grep -qF -- "$3" "$2" 2>/dev/null; then
    pass "$1"
  else
    fail "$1" "missing literal: $3"
  fi
}

has_no_literal() {
  # has_no_literal <label> <file> <fixed-string>
  if [ ! -f "$2" ]; then
    fail "$1" "file missing: $2"
  elif grep -qF -- "$3" "$2" 2>/dev/null; then
    fail "$1" "forbidden literal present: $3"
  else
    pass "$1"
  fi
}

has_no_key() {
  # has_no_key <label> <file> <yaml-key> — key at any YAML indentation.
  if [ ! -f "$2" ]; then
    fail "$1" "file missing: $2"
  elif grep -qE "^[[:space:]]*${3}[[:space:]]*:" "$2" 2>/dev/null; then
    fail "$1" "forbidden material key: $3"
  else
    pass "$1"
  fi
}

# ------------------------------------------------------- CronJob contract ----
cronjob_required=(
  'suspend: true'
  'serviceAccountName: navidrome-client-password'
  'backoffLimit: 0'
  'readOnlyRootFilesystem: true'
  'mountPath: /tmp'
  'emptyDir: {}'
  'umask 077'
  '--data-urlencode "u@$admin_user_file"'
  '--data-urlencode "p@$client_pass_file"'
  "--data-urlencode 'v=1.16.1'"
  "--data-urlencode 'c=client-password-job'"
  '-H @"$header_file"'
  'verify_attempt=$attempt ping_status=${ping_status:-none}'
  'echo "status=already_set"'
  '"currentPassword":"%s"'
  'k8s:io.kubernetes.pod.namespace: media'
  'io.cilium.k8s.policy.serviceaccount: navidrome-client-password'
  'port: "4533"'
)
cronjob_forbidden=(
  'set -x'
  'app.kubernetes.io/component'
  'echo "$token"'
  'echo "$client_pass"'
  'echo "$admin_pass"'
)

has_literal "CronJob file present" "$CRONJOB" 'kind: CronJob'
for literal in "${cronjob_required[@]}"; do
  has_literal "CronJob requires: $literal" "$CRONJOB" "$literal"
done
for literal in "${cronjob_forbidden[@]}"; do
  has_no_literal "CronJob forbids: $literal" "$CRONJOB" "$literal"
done

# Extract the literal shell from `args: - |` with awk only (no yq dependency),
# then syntax-check it. Stop at the first line dedented to the list marker.
awk '
  /^[[:space:]]*args:[[:space:]]*$/ { in_args=1; next }
  in_args && /^[[:space:]]*-[[:space:]]*[|][[:space:]]*$/ {
    indent = match($0, /[^ ]/) - 1
    in_script = 1
    next
  }
  in_script {
    if ($0 ~ /^[[:space:]]*$/) { print ""; next }
    cur = match($0, /[^ ]/) - 1
    if (cur <= indent) { exit }
    prefix = sprintf("%*s", indent + 2, "")
    sub("^" prefix, "", $0)
    print
  }
' "$CRONJOB" > "$SB/embedded.sh"

if [ ! -s "$SB/embedded.sh" ] || ! grep -qF 'umask 077' "$SB/embedded.sh"; then
  fail "embedded shell extracted from args: - |" "extraction is empty or missed the script body"
else
  pass "embedded shell extracted from args: - |"
fi
if bash -n "$SB/embedded.sh" > "$SB/bash-n.out" 2> "$SB/bash-n.err"; then
  pass "embedded shell passes bash -n"
else
  fail "embedded shell passes bash -n" "$(head -n 2 "$SB/bash-n.err" | tr '\n' ' ')"
fi

# ------------------------------------------------- ExternalSecret contract ---
es_required=(
  'name: navidrome-admin'
  'namespace: media'
  'key: k8s/media/navidrome/client'
  'secretKey: admin_username'
  'secretKey: admin_password'
  'secretKey: client_password'
)

has_literal "ExternalSecret file present" "$EXTERNAL_SECRET" 'kind: ExternalSecret'
for literal in "${es_required[@]}"; do
  has_literal "ExternalSecret requires: $literal" "$EXTERNAL_SECRET" "$literal"
done
has_no_literal "ExternalSecret forbids: stringData:" "$EXTERNAL_SECRET" 'stringData:'

# ------------------------------------------------------------- ODD log -------
for literal in \
  'declarado pero no aplicado' \
  'no aplicado**, requiere aprobación/converge humano'
do
  has_literal "ODD log records: $literal" "$ODD_LOG" "$literal"
done

# ------------------------------------------------------------ /tmp artifacts --
# /tmp is ephemeral: these checks are opportunistic. When an artifact exists it
# is checked as text; an absent artifact is skipped, never treated as a pass.
if [ -f "$PROPOSAL" ]; then
  for key in value values material data raw secretValue; do
    has_no_key "proposal has no material key: $key" "$PROPOSAL" "$key"
  done
else
  printf 'SKIP  proposal artifact absent: %s\n' "$PROPOSAL"
fi

if [ -f "$MAP" ]; then
  for key in value values material data raw secretValue; do
    has_no_key "map has no material key: $key" "$MAP" "$key"
  done
  line_no=0
  while IFS= read -r line || [ -n "$line" ]; do
    line_no=$((line_no + 1))
    case "$line" in
      ''|'#'*) continue ;;
    esac
    if printf '%s\n' "$line" | grep -qE '^[A-Za-z_][A-Za-z0-9_./-]*:/tmp/[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$'; then
      pass "map line $line_no has KEY:/tmp/path shape"
    else
      fail "map line $line_no has KEY:/tmp/path shape" "expected KEY:/tmp/path, got a different shape"
    fi
    path="${line#*:}"
    case "$path" in
      *..*|*//*|*/)
        fail "map line $line_no stays inside /tmp" "path escapes /tmp: $path"
        ;;
      *)
        pass "map line $line_no stays inside /tmp"
        ;;
    esac
  done < "$MAP"
  if [ "$line_no" -eq 0 ]; then
    fail "map is not empty" "no KEY:/tmp/path lines found"
  fi
else
  printf 'SKIP  map artifact absent: %s\n' "$MAP"
fi

# ----------------------------------------------------------------- summary ---
printf '\n%s\n' "------------------------------------------------------------"
printf 'navidrome client-password static contract: %d passed, %d failed\n' "$PASSED" "$FAILED"
if [ "$FAILED" -gt 0 ]; then
  exit 1
fi
printf 'PASS: navidrome client-password static contract\n'
exit 0
