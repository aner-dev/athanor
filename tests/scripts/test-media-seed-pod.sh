#!/usr/bin/env bash
# Verify the seed pod shape and fail-closed path through a stub kubectl.
set -euo pipefail
cd "$(dirname "$0")/../.."

s="$(mktemp -d)"
trap 'rm -rf "$s"' EXIT
mkdir -p "$s/stub" "$s/fixture"
printf fake >"$s/fixture/a.cbz"
printf fake >"$s/fixture/b.CBR"
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'printf "%s\n" "$*" >> "$KUBECTL_LOG"' \
  'cmd=""; for a in "$@"; do case "$a" in apply|wait|cp|exec|delete) cmd=$a;; esac; done' \
  '[[ $cmd == apply ]] && cat > "$POD_YAML"' \
  '[[ -n ${STUB_FAIL_ON:-} && " $* " == *" $STUB_FAIL_ON "* ]] && exit 1' \
  '[[ $cmd == exec ]] && printf "a.cbz\n"' \
  'exit 0' >"$s/stub/kubectl"
chmod +x "$s/stub/kubectl"

export PATH="$s/stub:$PATH" KUBECTL_LOG="$s/log" POD_YAML="$s/pod.yaml"

set +e
bash mise/tasks/cluster/media-seed "$s/fixture" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL: write without --yes exited $rc" >&2; exit 1; }
[ ! -s "$KUBECTL_LOG" ] || { echo "FAIL: refused run called kubectl" >&2; exit 1; }

bash mise/tasks/cluster/media-seed "$s/fixture" --yes >/dev/null 2>&1
grep -q -- "-n media cp $s/fixture/a.cbz media-seed-" "$KUBECTL_LOG" || {
  echo "FAIL: kubectl cp missing" >&2; exit 1; }
[ "$(yq -r '.spec.volumes|length' "$POD_YAML")" = 1 ] || {
  echo "FAIL: expected exactly one volume entry" >&2; exit 1; }
[ "$(yq -r '.spec.volumes[0].persistentVolumeClaim.claimName' "$POD_YAML")" = qbittorrent-data ] || {
  echo "FAIL: wrong claim" >&2; exit 1; }
[ "$(yq -r '.spec.containers[0].volumeMounts[0].subPath' "$POD_YAML")" = media/comics ] || {
  echo "FAIL: wrong subPath" >&2; exit 1; }
yq -e '.spec.containers[0].securityContext.runAsUser==568 and .spec.containers[0].securityContext.seccompProfile.type=="RuntimeDefault"' "$POD_YAML" >/dev/null || {
  echo "FAIL: pod is not PSS-restricted" >&2; exit 1; }

: >"$KUBECTL_LOG"
if STUB_FAIL_ON=wait bash mise/tasks/cluster/media-seed "$s/fixture" --yes >/dev/null 2>&1; then
  echo "FAIL: forced wait failure did not propagate" >&2; exit 1
fi
grep -q -- 'delete pod media-seed-' "$KUBECTL_LOG" || {
  echo "FAIL: cleanup trap did not delete the pod" >&2; exit 1; }

echo "media:seed pod-shape tests PASS"
