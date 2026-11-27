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
   - `cp /etc/containers/systemd/{crw,searxng}.container ~/.config/containers/systemd/`
   - `systemctl --user daemon-reload`
   - `systemctl --user enable --now crw searxng`
5. Stop and remove the rootful containers: `doas podman rm -f crw searxng` (rootful socket).
6. Verify rootless enforce: `podman run --rm --memory=50m ...` must OOM-kill. Run `containers/fetch-stack/smoke.sh`.
7. Remove the rootful workaround and the doas session toolkit (`rm /etc/doas.d/99-fetch-session.conf`).
8. Remove the dedicated cgroup: `rmdir /sys/fs/cgroup/podman-aner` (or reboot clears it).
9. Update TIL `2026-11-06-podman-rootless-cgroup-delegation` with the resolved state.

## Post-migration verification

- `podman info | grep -i cgroup` → `cgroupManager: systemd`.
- `containers/fetch-stack/smoke.sh` green with bounded RSS (< 2.5 GB per container).
- No rootful podman usage for operator tooling (rootful socket reserved for k3d validation per ADR-099).

- [ ] **PENDING — FOSS Maps public-transit spike/productization gate (post-switch, fresh session).** Owner: whoever runs the first post-Arch/systemd session; do not execute before the reinstall/repartition is complete. Context: typed A→B address routing, fastest/shortest car mode and the canonical viewer are already merged (`odd/tasks/maps-typed-ab.md`, ADR-132, PRs #755/#757/#758); the only unfinished work is T8/T9 of that ODD. Start by reading `odd/tasks/maps-typed-ab.md` §Tasks and §Log L5-L8, `docs/adr/132-decloud-geo-stack.md`, and `docs/guides/arch-reinstall-plan.md`. Put OSM PBF, GTFS zips and any built graph on the new larger data mount (planned `/srv/geo`), never on root. Run a time-boxed MOTIS-first spike outside the cluster with OSM Argentina + official BA colectivos/subte/trenes GTFS. Pass gates before productizing: build ≤30 min, peak RAM ≤4 GiB, steady RAM ≤2 GiB, graph ≤10 GiB, and a sane AMBA walk+bus/train itinerary. Official feeds are from 2019 and the portal says GTFS/API datasets are suspended; `extend-calendar` is acceptable only for a clearly labelled static/scheduled reference. Realtime token and GTFS-RT are a separate later gate. Google Maps via Tor is forbidden by the FOSS/no-Big-Tech constraint. No further action from the session that wrote this item.

## References

- TIL: `docs/til/2026-11-06-podman-rootless-cgroup-delegation.md`
- ADR-099: persistent rootful socket for k3d validation.
- Quadlets: `containers/fetch-stack/`.
- Task: `odd/tasks/fetch-observation.md` (T-REDEPLOY).
- FOSS Maps continuation: `odd/tasks/maps-typed-ab.md` (T8/T9), `docs/adr/132-decloud-geo-stack.md`, `docs/guides/arch-reinstall-plan.md`.
