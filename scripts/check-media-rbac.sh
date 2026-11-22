#!/usr/bin/env bash
#
# check-media-rbac.sh — read-only, fixtures-only check of the media RBAC baseline.
#
# Scans committed YAML under a fixture directory (normally apps/media/) for
# Role / ClusterRole grants of pods/exec, pods/portforward or pods/attach that
# reach the media namespace, including resource wildcards (* and pods/*) that
# imply all three. A Role is in scope when its metadata.namespace is
# media, or when the fixture directory itself is named media (kustomize-style
# namespace). A ClusterRole is always in scope: it is cluster-wide by shape.
# No cluster access, no writes, no YAML library — bash + find/sort/awk only.
#
# Usage: check-media-rbac.sh <fixture-dir> | --self-test | --help
# Exit 0 = no grants; 1 = forbidden grants found; 2 = usage error.

set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-media-rbac.sh <fixture-dir> | --self-test | --help

Read-only check of committed Role/ClusterRole manifests under <fixture-dir>:
rejects pods/exec, pods/portforward, pods/attach (or resource wildcards) in media.
--self-test generates its own temp fixtures; no cluster access or repo writes.
EOF
}

scan() {
  local dir="${1%/}" file rel
  local manifests=0 roles=0 total=0 rc=0
  local -a files=() tokens=(pods/exec pods/portforward pods/attach)
  local -A count=() first=()

  while IFS= read -r file; do files+=("$file"); done < <(
    find "$dir" -type f \( -name '*.yaml' -o -name '*.yml' \) -print | sort
  )
  manifests=${#files[@]}

  while IFS=$'\t' read -r kind a b c; do
    case "$kind" in
      ROLE) roles=$((roles + 1)) ;;
      HIT)
        count["$a"]=$(( ${count["$a"]:-0} + 1 ))
        [[ -n ${first["$a"]:-} ]] || first["$a"]="$b:$c"
        ;;
    esac
  done < <(
    for file in "${files[@]}"; do
      rel="${file#"$dir"/}"
      awk -v name="$rel" -v fbase="${dir##*/}" '
        function flush() {
          if (kind == "Role" || kind == "ClusterRole") {
            if (kind == "ClusterRole" || ns == "media" || (ns == "" && fbase == "media")) {
              printf "ROLE\t%s\n", name
              for (i = 1; i <= n; i++) {
                wild = (doc[i] ~ /^[[:space:]]*-?[[:space:]]*resources:/ &&
                        (doc[i] ~ /(^|[^[:alnum:]_/-])\*([^[:alnum:]_/-]|$)/ ||
                         doc[i] ~ /(^|[^[:alnum:]_/-])pods\/\*([^[:alnum:]_/-]|$)/))
                for (t = 1; t <= 3; t++)
                  if (wild || doc[i] ~ pats[t])
                    printf "HIT\t%s\t%s\t%d\n", tokens[t], name, lno[i]
              }
            }
          }
          n = 0; kind = ""; ns = ""
        }
        BEGIN {
          tokens[1] = "pods/exec"; tokens[2] = "pods/portforward"; tokens[3] = "pods/attach"
          pats[1] = "(^|[^[:alnum:]_/-])pods/exec([^[:alnum:]_/-]|$)"
          pats[2] = "(^|[^[:alnum:]_/-])pods/portforward([^[:alnum:]_/-]|$)"
          pats[3] = "(^|[^[:alnum:]_/-])pods/attach([^[:alnum:]_/-]|$)"
        }
        /^[[:space:]]*---[[:space:]]*$/ { flush(); next }
        {
          n++; doc[n] = $0; lno[n] = FNR
          if (kind == "" && $0 ~ /^[[:space:]]*kind:[[:space:]]*(Role|ClusterRole)[[:space:]]*$/) {
            kind = $0
            sub(/^[[:space:]]*kind:[[:space:]]*/, "", kind)
            sub(/[[:space:]]*$/, "", kind)
          }
          if (ns == "" && $0 ~ /^[[:space:]]*namespace:[[:space:]]*media[[:space:]]*$/) ns = "media"
        }
        END { flush() }
      ' "$file"
    done
  )

  printf 'check-media-rbac: %d manifest(s), %d media role(s)\n' "$manifests" "$roles"
  for ((i = 0; i < 3; i++)); do
    token="${tokens[$i]}"
    if [[ ${count["$token"]:-0} -eq 0 ]]; then
      printf '[%d] %s: OK\n' "$((i + 1))" "$token"
    else
      printf '[%d] %s: FAIL (%s)\n' "$((i + 1))" "$token" "${first["$token"]}"
      total=$((total + ${count["$token"]}))
    fi
  done
  if [[ "$total" -gt 0 ]]; then
    printf 'FAIL: %d forbidden grant(s)\n' "$total"
    return 1
  fi
  printf 'PASS: no forbidden subresource grants\n'
}

SELF_TMP=""
self_test() {
  local out rc
  SELF_TMP="$(mktemp -d)"
  trap 'rm -rf "$SELF_TMP"' EXIT
  local tmp="$SELF_TMP"
  mkdir -p "$tmp/clean" "$tmp/dirty"

  printf '%s\n' \
    'apiVersion: rbac.authorization.k8s.io/v1' 'kind: Role' 'metadata:' \
    '  name: media-read' '  namespace: media' 'rules:' \
    '  - apiGroups: [""]' '    resources: ["pods", "pods/log"]' \
    '    verbs: ["get", "list", "watch"]' > "$tmp/clean/rbac.yaml"
  printf '%s\n' \
    'apiVersion: rbac.authorization.k8s.io/v1' 'kind: Role' 'metadata:' \
    '  name: other-exec' '  namespace: other' 'rules:' \
    '  - apiGroups: [""]' '    resources: ["pods/exec"]' \
    '    verbs: ["create"]' > "$tmp/clean/other.yaml"
  printf '%s\n' \
    'apiVersion: rbac.authorization.k8s.io/v1' 'kind: Role' 'metadata:' \
    '  name: media-exec' '  namespace: media' 'rules:' \
    '  - apiGroups: [""]' '    resources: ["pods/exec"]' \
    '    verbs: ["create"]' > "$tmp/dirty/rbac.yaml"

  if out="$(scan "$tmp/clean")"; then rc=0; else rc=$?; fi
  [[ "$rc" -eq 0 && "$out" == "$(printf '%s\n' \
    'check-media-rbac: 2 manifest(s), 1 media role(s)' \
    '[1] pods/exec: OK' '[2] pods/portforward: OK' '[3] pods/attach: OK' \
    'PASS: no forbidden subresource grants')" ]] || {
      echo "check-media-rbac self-test: clean fixture unexpectedly failed" >&2
      printf '%s\n' "$out" >&2
      return 1
    }

  if out="$(scan "$tmp/dirty")"; then rc=0; else rc=$?; fi
  [[ "$rc" -eq 1 && "$out" == "$(printf '%s\n' \
    'check-media-rbac: 1 manifest(s), 1 media role(s)' \
    '[1] pods/exec: FAIL (rbac.yaml:8)' '[2] pods/portforward: OK' \
    '[3] pods/attach: OK' 'FAIL: 1 forbidden grant(s)')" ]] || {
      echo "check-media-rbac self-test: dirty fixture unexpectedly passed" >&2
      printf '%s\n' "$out" >&2
      return 1
    }

  echo "check-media-rbac self-test: 2 case(s) passed"
}

SELF=0
FIXTURE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --self-test) SELF=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*|'')
      echo "check-media-rbac: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      [[ -z "$FIXTURE" ]] || { echo "check-media-rbac: only one fixture directory" >&2; exit 2; }
      FIXTURE="$1"; shift
      ;;
  esac
done

if [[ "$SELF" -eq 1 ]]; then
  [[ -z "$FIXTURE" ]] || { echo "check-media-rbac: --self-test takes no fixture" >&2; exit 2; }
  self_test
  exit 0
fi
if [[ -z "$FIXTURE" ]]; then
  usage >&2
  exit 2
fi
if [[ ! -d "$FIXTURE" ]]; then
  echo "check-media-rbac: fixture directory not found: $FIXTURE" >&2
  exit 2
fi
scan "$FIXTURE"
