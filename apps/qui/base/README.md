# qui — workload notes

Human-facing UI for the qBittorrent instance in this namespace. Chartless
vehicle: bjw-s `app-template` 5.3.0 on the shared OCI pin (ADR-113; upstream
ships Docker images only, no chart, so there is nothing to vendor or mirror).

## Decisions that are load-bearing

| Decision | Why |
| :--- | :--- |
| Runs in namespace `qbittorrent`, not `media` | Local Filesystem Access (folder cleanup, leftover deletion, cross-seed file ops) requires qBit's paths at **identical** paths, and qBit's data is the `qbittorrent-data` PVC here — a PVC cannot cross namespaces. Reversible in one move if qBit ever migrates. |
| `strategy: Recreate` | One RWO PVC holding `qui.db` + WAL/SHM and `config.toml`: a surge pod would deadlock on the attach and a second writer against sqlite WAL is corruption. |
| Probes are `exec` on loopback, not `httpGet` | `QUI__ALLOWED_HOSTS` validates the received `Host` and exempts health requests only when the immediate peer is loopback. A kubelet `httpGet` arrives from the node IP with `Host` = pod IP and is answered `400`, so the pod would never become Ready. Same paths, loopback transport (`curl` ships in the image). |
| `QUI__SESSION_SECRET` from ESO, never rotated | It encrypts the stored qBit instance passwords. Rotating it forces re-entering every instance credential in the UI; the contract entry is `rotationClass: none`. |
| No `QUI__AUTH_DISABLED` | Upstream requires an explicit bad-idea acknowledgement flag; the built-in Forms auth (single user) is the current posture. OIDC keys are recorded for the post-SSO bind, not enabled. |
| qui's native backups **complement** Longhorn | qui writes snapshots to `/config/backups`; the Longhorn `qui` RecurringJob group covers all of `/config`. `config.toml` and `qui.db` must restore **together** — `config.toml` holds the secret that decrypts the DB. |

The `/data` mount that would actually enable Local Filesystem Access is
deliberately **not** present yet: it grants qui write/delete reach over the
media volume, which is a separate authorization. Enabling it is one edit
(`persistence.data.existingClaim: qbittorrent-data` with a **single**
`globalMounts: [{path: /data}]` — the three-subPath shape returns `EXDEV` on
`link(2)` and breaks hardlinks, D2 Option A / #389). The `torrents/complete`,
`torrents/incomplete` and `media` directories already exist under that mount
(qBit's `init-data-dirs` creates them).

## Exposure

Internal only: `qui.athanor.local` through `internal-gateway` (no
external-gateway parent anywhere). `*arr` apps keep talking to qBit **direct**,
not through qui's `/proxy/:key` endpoint. Metrics (9074) stay off until
basic-auth is configured for them.

## First run

1. Reconcile, then open `https://qui.athanor.local` (internal network).
2. Create the single user account in the UI (qui keeps one user; the password
   lives as a hash in `qui.db` and in KeePassXC, never in git).
3. Add the qBit instance (field-by-field reference in `ui-settings.md`):
   `http://qbittorrent.qbittorrent.svc.cluster.local:8080`
   with the credentials from `qbittorrent-secrets`.
4. After a `/config` snapshot exists, run the restore drill from
   `odd/tasks/qui.md` T5.

## Restore notes

`/config` restores as a unit. If only `qui.db` is restored without its
`config.toml` (or vice versa), the stored instance passwords cannot be
decrypted and must be re-entered — restore both or neither.
