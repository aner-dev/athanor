# Systemd migration — operations reference (OpenRC → systemd)

Status: planned. Operator will switch the workstation init from OpenRC to systemd in the near future. This document is the checklist for that switch as it affects container tooling and cgroup delegation. Not an ADR; an operational playbook.

## Why

Under OpenRC (current), rootless podman cannot enforce `--memory` limits: cgroup v2 virtual files (`cgroup.procs`, `memory.max`) stay root-owned, so the user cannot create/move cgroups, and `--memory` is silently ignored (see TIL `2026-11-06-podman-rootless-cgroup-delegation`). Delegation via `chown` on the cgroup directory does not propagate to virtual files.

Under systemd, the user manager creates a delegated `user@<uid>.service` slice with proper ownership, so rootless podman enforces memory limits natively.

## Pre-migration (now, on OpenRC)

- Fetch stack runs **rootful** via the existing `podman-rootful-k3d` socket (`/run/podman-rootful/podman.sock`) to get real `--memory=2g` enforcement. Quadlets are kept **rootless** in the repo as the target state.
- Doas session toolkit installed at `/etc/doas.d/99-fetch-session.conf` (temporary; remove on session close).
- Dedicated cgroup `/sys/fs/cgroup/podman-aner` created as a (non-functional) fallback; harmless, can be removed.

## Migration steps (when switching init)

1. Install systemd (Artix: `artix-sysvcompat` removal + `systemd` package; reboot into systemd).
2. Enable and start the user manager: `systemctl --user enable --now` for services; `loginctl enable-linger aner`.
3. Verify delegation: `podman info` must report `cgroupManager: systemd` (not `cgroupfs`).
4. Move fetch quadlets from rootful (system units in `/etc/containers/systemd/`) to rootless (user units in `~/.config/containers/systemd/`):
   - `cp /etc/containers/systemd/{crawl4ai,searxng}.container ~/.config/containers/systemd/`
   - `systemctl --user daemon-reload`
   - `systemctl --user enable --now crawl4ai searxng`
5. Stop and remove the rootful containers: `doas podman rm -f crawl4ai searxng` (rootful socket).
6. Verify rootless enforce: `podman run --rm --memory=50m ...` must OOM-kill. Run `containers/fetch-stack/smoke.sh`.
7. Remove the rootful workaround and the doas session toolkit (`rm /etc/doas.d/99-fetch-session.conf`).
8. Remove the dedicated cgroup: `rmdir /sys/fs/cgroup/podman-aner` (or reboot clears it).
9. Update TIL `2026-11-06-podman-rootless-cgroup-delegation` with the resolved state.

## Post-migration verification

- `podman info | grep -i cgroup` → `cgroupManager: systemd`.
- `containers/fetch-stack/smoke.sh` green with bounded RSS (< 2.5 GB per container).
- No rootful podman usage for operator tooling (rootful socket reserved for k3d validation per ADR-099).

## References

- TIL: `docs/til/2026-11-06-podman-rootless-cgroup-delegation.md`
- ADR-099: persistent rootful socket for k3d validation.
- Quadlets: `containers/fetch-stack/`.
- Task: `odd/tasks/fetch-observation.md` (T-REDEPLOY).
