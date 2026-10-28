#!/usr/bin/env bash
# session-stop.sh — close the validation day. HUMAN ONLY. The user socket stays
# up (daily driver + runners); only the rootful session daemon stops.
set -euo pipefail

echo "==> [session-stop] 1/3 clusters must be empty first"
if k3d cluster list 2>/dev/null | grep -q "No clusters"; then
  echo "no clusters (clean)"
else
  echo "clusters still exist — run 'mise run k3d:down' (and instant-down) first" >&2
  k3d cluster list || true
  exit 1
fi

echo "==> [session-stop] 2/3 stop rootful (human sudo)"
sudo systemctl stop podman-rootful-k3d

echo "==> [session-stop] 3/3 verify gone"
if ss -lx 2>/dev/null | grep -q podman-rootful; then
  echo "rootful socket still present" >&2
  exit 1
fi
echo "rootful stopped (0 expected above)"
