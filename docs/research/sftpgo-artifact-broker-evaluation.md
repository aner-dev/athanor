# SFTPGo as artifact broker for the mobile lane — evaluation

Status: **rejected for now (overkill)**, with explicit flip triggers.
Date: 2026-11-26. Scope: the artifact-transfer axis of the mobile-PC integration.
Related: `docs/research/` sibling notes on the phone lane; `.agents/skills/phone-node/SKILL.md`.

## The need under evaluation

One phone (`honor-x6a-plus-1`, untagged tailnet node `100.64.0.3`) must move small
artifacts — screenshots, logs, a stray APK — to one PC over a private tailnet. The
operator also wants a durable answer for "tomorrow I need to pass an image to the PC",
not a one-off workaround.

The primitives already available or decided:

| Need | Primitive | State |
| ---- | --------- | ----- |
| Agent pulls/orders artifacts from the PC | `scp` over the Termux `sshd` | being stood up (L1) |
| Phone pushes with no terminal, from outside | Taildrop | viable, blocked by the tagged-node rule |
| Human, same LAN, share sheet | KDE Connect | separate lane (`feat/host-device-bridge`) |
| Continuous folder sync | Syncthing | deferred by the operator |
| Ad-hoc HTTP endpoint on the PC | "drop server" | rejected: symptom, not design |

## What SFTPGo is

`github.com/drakkan/sftpgo` — a Go, event-driven file-transfer server.

- **Protocols:** SFTP, HTTP/S, FTP/S, WebDAV.
- **Backends:** local FS, encrypted local FS, S3-compatible, GCS, Azure Blob, remote SFTP.
- **Features:** virtual users (no OS accounts), per-user/group quotas, bandwidth limits,
  virtual folders, key/password/MFA auth, OIDC on the HTTP bindings, event rules/hooks,
  IP defender and rate limiting, admin + user web UI, SQLite/bolt/MySQL/Postgres state.
- **Weight:** distroless-slim image ≈24.5 MB amd64 (default ≈56 MB); idle RSS measured by
  third parties ≈26 MB (unofficial).
- **License:** AGPL-3.0-only plus a `NOTICE` adding restrictions on the proprietary
  KeenThemes UI.

It is a competent, well-maintained project. The question is not quality, it is marginal value.

## What it adds over `sshd` + `scp` that this lane already runs

Exactly six things, and nothing else:

1. Upload from a **phone browser with no client app**.
2. **Quotas** and retention per uploader.
3. **Object-store-backed** inbox (S3).
4. **Audit / event hooks**.
5. **Protocol breadth** for foreign clients (FTP/S, WebDAV).
6. No OS account per uploader (virtual users).

## Why it is overkill today

- `sshd` already supplies authentication, encryption, per-user confinement and zero new
  daemons. SFTPGo would add a **second auth store, a second listener set, a state database
  and a web surface** to patch — for one phone and one PC.
- The transfer is on a **private tailnet**: the host is not exposed, so the "web UI for
  anonymous uploaders" argument does not bite.
- Totals are tiny and single-user; quotas and audit answer questions nobody is asking.
- AGPL + extra NOTICE restrictions are a licensing surface the operator does not need for
  a copy of `scp`.

## How we know whether the four needs will ever appear

We cannot know the future, so the honest method is **not to guess but to define triggers**:
observable conditions that, when they first appear, re-open the decision. The cost of
switching later is low (a container and roughly half an hour), which is exactly why
building it on speculation is the expensive choice today.

| Flip trigger | Observable signal | Then |
| ------------ | ----------------- | ---- |
| Upload from the phone's **browser** (no app, no shell) | someone opens a URL to hand over a file, and `scp` is not available on that side | adopt SFTPGo with the HTTP binding only |
| A **second uploader** appears (not the operator) | a person or a device that must not get an SSH account | adopt; virtual users are the reason |
| The inbox must live in **S3/object storage** | the bytes must outlive the host or be replicated | adopt, or use the object store directly |
| **Audit or quota** becomes a requirement | someone asks "who uploaded what, how much" | adopt; event hooks + quotas are the answer |

Signals that must **not** trigger adoption: a single large file (use `scp`), a folder that
keeps changing (that is Syncthing's axis), or clipboard (that is `termux-clipboard-*`).

## If it is ever adopted

- Deploy as a workload with the repo's namespace + CNP contract (ADR-040/ADR-061); every
  listener port needs an explicit rule. Do not expose it outside the tailnet.
- Verification by effect: upload a file from a phone browser to the SFTPGo HTTP endpoint,
  confirm it lands in the configured inbox directory with the expected ownership, and
  confirm the same upload fails with the user disabled.
- Keep `sshd` as the agent's channel regardless; SFTPGo is an additive surface, not a
  replacement for the exec lane.

## Unverified

- SFTPGo's official minimum RAM and its latest tagged release (both read from third-party
  pages at evaluation time; the Docker tags seen were `v2.7.5` and `edge-*`).
- Idle RSS (~26 MB) is a third-party measurement, not an upstream guarantee.
- The exact behaviour of the OIDC binding against an Authelia client in this homelab was
  not tested (out of scope while the verdict is "do not deploy").
