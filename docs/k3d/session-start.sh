#!/usr/bin/env bash
# session-start.sh — pre-session k3d (systemd, post-Arch). HUMAN ONLY, once per
# workday. Never the agent (contains sudo), never in CI.
# ADR-099: rootful unit is persistently installed, manually started per SESSION
# (never per-loop, never enable-at-boot, never TCP).
set -euo pipefail

echo "==> [session-start] 1/5 user socket (no sudo)"
loginctl enable-linger "${USER}" 2>/dev/null || true
systemctl --user enable --now podman.socket
systemctl --user is-active podman.socket

echo "==> [session-start] 2/5 rootful manual (the only sudo here)"
sudo systemctl start podman-rootful-k3d
ls -l /run/podman-rootful/podman.sock

echo "==> [session-start] 3/5 probes (fail-fast, nothing follows on red)"
test -S /run/podman-rootful/podman.sock || { echo "rootful socket missing" >&2; exit 1; }
if mkdir /sys/fs/cgroup/k3d-write-probe 2>/dev/null; then
  rmdir /sys/fs/cgroup/k3d-write-probe
  echo "cgroup delegable (rootless possible)"
else
  echo "no delegation (rootful mandatory)"
fi

echo "==> [session-start] 4/5 wiring (no daemon, instant)"
mise run k3d:up --dry-run
mise exec -- flux check --pre

echo "==> [session-start] 5/5 base freshness (read-only, no prune here)"
git fetch forgejo

echo "==> paste (zsh-safe, one line):"
echo 'export DOCKER_HOST=unix:///run/podman-rootful/podman.sock DOCKER_SOCK=$DOCKER_HOST'
