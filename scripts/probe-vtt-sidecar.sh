#!/usr/bin/env bash
# Pilot only: inject one VTT sidecar into one existing ABS item, rescan, inspect.
set -euo pipefail

vtt="$1"
item_dir="$2"      # e.g. media/audiobooks/Criton... (relative to claim root)
audio_stem="$3"    # e.g. JECswDISL4s
item_id="$4"

[ -f "$vtt" ] || { echo "probe-vtt: missing VTT: $vtt" >&2; exit 2; }
[ -n "${ABS_API_KEY:-}" ] || { echo "probe-vtt: ABS_API_KEY required" >&2; exit 2; }

pod="vtt-probe-$$"
claim="qbittorrent-data"
target="/data/${item_dir}/${audio_stem}.vtt"

cleanup() { kubectl -n media delete pod "$pod" --ignore-not-found --wait=false >/dev/null 2>&1 || true; }
trap cleanup EXIT

printf '%s\n' \
  'apiVersion: v1' \
  'kind: Pod' \
  'metadata:' \
  "  name: $pod" \
  '  namespace: media' \
  'spec:' \
  '  restartPolicy: Never' \
  '  containers:' \
  '    - name: inject' \
  '      image: docker.io/library/python:3.12-slim-bookworm@sha256:935c3c5b12357a7e10caa9c1e6ca5692344d97cf229832ef584be2cec9fc03df' \
  '      command: ["sh", "-c", "sleep 600"]' \
  '      securityContext:' \
  '        runAsNonRoot: true' \
  '        runAsUser: 568' \
  '        runAsGroup: 568' \
  '        allowPrivilegeEscalation: false' \
  '        capabilities:' \
  '          drop: ["ALL"]' \
  '        seccompProfile:' \
  '          type: RuntimeDefault' \
  '      volumeMounts:' \
  '        - name: media' \
  '          mountPath: /data' \
  '  securityContext:' \
  '    fsGroup: 568' \
  '  volumes:' \
  '    - name: media' \
  '      persistentVolumeClaim:' \
  "        claimName: $claim" \
  | kubectl -n media apply -f - >/dev/null

kubectl -n media wait --for=condition=Ready "pod/$pod" --timeout=120s >/dev/null
kubectl -n media cp "$vtt" "$pod:$target"
kubectl -n media exec "$pod" -- chown 568:568 "$target"

python3 - "$item_id" <<'PY'
import json, os, sys, urllib.request
item_id = sys.argv[1]
base = os.environ.get("ABS_URL", "https://audiobookshelf.athanor.local").rstrip("/")
token = os.environ["ABS_API_KEY"]
def req(path, method="GET", payload=None):
    data = json.dumps(payload).encode() if payload is not None else None
    headers = {"Authorization": f"Bearer {token}", "Accept": "application/json"}
    if data:
        headers["Content-Type"] = "application/json"
    r = urllib.request.Request(base + path, data=data, headers=headers, method=method)
    with urllib.request.urlopen(r, timeout=120) as resp:
        body = resp.read().decode("utf-8", "replace")
        try:
            return resp.status, json.loads(body) if body else None
        except json.JSONDecodeError:
            return resp.status, body
lib = next(x for x in req("/api/libraries")[1]["libraries"] if x["name"] == "audiobooks")
req(f"/api/libraries/{lib['id']}/scan", "POST")
for _ in range(20):
    status, item = req(f"/api/items/{item_id}")
    files = item.get("libraryFiles") or []
    names = [f.get("metadata", {}).get("filename") for f in files]
    if any(n and n.endswith(".vtt") for n in names):
        print(json.dumps({"library_files": names}, ensure_ascii=False))
        break
    import time; time.sleep(2)
else:
    print(json.dumps({"library_files": names, "vtt_visible": False}, ensure_ascii=False))
PY

printf 'probe-vtt: injected %s\n' "$target"
