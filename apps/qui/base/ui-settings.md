# qui — UI settings reference

Field-by-field reference for the two things a human configures in the qui UI
after first reconcile. No secret VALUES live here (or anywhere in git): this
file names the credential homes, never their contents.

## 1. The single user account

Created once in the UI on first run (`https://qui.athanor.local`, internal
network only). qui keeps exactly one user as a password HASH in `qui.db`.

| Item | Value |
| ---- | ----- |
| Username | your choice (human-held) |
| Password | human-held, stored in KeePassXC as the qui-login entry |

Rules (S5/L6d, load-bearing): the login password is NEVER projected through
ESO and NEVER seeded into OpenBao — same credential in two homes with no
consumer reading the second one. Its only homes are `qui.db` + KeePassXC.
If you lose it, the account is recovered in the UI, not in git.

## 2. The qBittorrent instance entry

qui talks to qBit DIRECT (S7 — never through the `/proxy/:key` endpoint).

| Field | Value |
| ----- | ----- |
| Instance name | `athanor` (free label) |
| URL | `http://qbittorrent.qbittorrent.svc.cluster.local:8080` |
| Authentication type | `username and password` |
| Username / Password | from `qbittorrent-secrets` (OpenBao + KeePassXC entry — reuse it, do not duplicate it) |
| HTTP basic authentication | off (qBit sits direct, behind no basic-auth proxy) |
| Skip TLS verification | n/a (plain `http://` in-cluster, nothing to verify) |
| Local filesystem access | **off** (the `/data` mount is deliberately absent — L6e; enabling it without the mount does nothing) |

Notes:

- In-cluster DNS resolves the URL; port 8080 is the qBit WebUI, allowed both
  ways by the `qui ↔ qbittorrent` CNP pair (S9).
- qui encrypts the stored instance password with `QUI__SESSION_SECRET`
  (stable, `rotationClass: none`): rotating the secret forces re-entering
  this entry. Entering it in the UI is the only path — by design there is no
  ESO projection of instance credentials.
- OIDC is recorded but NOT enabled (S6, `odd/tasks/qui.md` L8): the bind
  happens in SSO-T6. Until then, Forms is the posture and
  `QUI__AUTH_DISABLED` must never be set.

## 3. Restore coupling (reminder)

`/config` restores as a unit: `config.toml` holds the session secret that
decrypts `qui.db`'s stored instance passwords. Restore both or neither —
otherwise this whole entry must be re-typed after the restore (see
`README.md` restore notes + `odd/tasks/qui.md` T5/S8).
