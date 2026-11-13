# Handoff — verification (T6, T7)

Phase: proof by effect, 2026-11-13. Read-only.

## T6 — the consumers and the volume

```
kubectl -n media get pods
navidrome   Running  ready  restarts 0
prowlarr    Running  ready  restarts 0
qbittorrent Running  gluetun restarting (no VPN configured — pre-existing, expected)
qui         Running  ready  restarts 0
slskd       Running  ready  restarts 0
soularr     Running  ready  restarts 0

kubectl -n longhorn-system get volumes.longhorn.io <vol>
state=attached  robustness=healthy
```

No manifest in `apps/media/slskd/` or `apps/media/soularr/` was changed to get there (that was the point of the verification).

## T7 — the Soulseek lane's deferred acceptance (full detail in `odd/tasks/soulseek-lane.md` L11)

1. `GET https://slskd.athanor.local/swagger/index.html` → 200, 735 bytes.
2. `GET https://slskd.athanor.local/metrics` → 200, 34 568 bytes; queue empty from `slskd_transfers_downloads_queued_users_current 0` and `_in_progress_users_current 0` (the API key lives in a Secret, so metrics rather than the API).
3. `soularr` logs, restarts 0: failed Lidarr resolve → `No releases wanted. Exiting...` → `Waiting for 3600 seconds`.
4. Hardlink probe inside the slskd pod: `fs xfs`, `ln` → identical inode `33554562`, probes removed.

Two defects found by the run and fixed on `fix/media-recovery-postmerge`: the `/health` claim (it answers `200 Healthy` while disconnected, contrary to the manifest comment) and `render-config.py` substituting a token inside a comment of its own template.
