---
name: gh-notifications
description: >
  Read GitHub notifications with the `gh` CLI and feed them into the homelab
  ntfy alerts pipeline. Use when an agent must poll GitHub notifications, set
  up or debug the notifications-to-ntfy poller, or handle the C3 credential
  (classic PAT, `notifications` scope) that the Notifications API requires.
  Covers the poll shape, the thread id + updated_at dedupe, the token
  expiry-header check, and the ntfy topic contract.
license: Apache-2.0
---

# GitHub Notifications → ntfy

You read GitHub notifications through the harness-wrapped `gh api notifications`
and hand the new ones to the ntfy pipeline. Doctrine lives in
`docs/conventions/github-cli-standard.md` (§2 C3, §5) and
`docs/conventions/watcher-scripts.md`; THIS skill is the executable layer.

The poller is a **consumer** of the GitHub harness, not part of it: the
harness owns auth, profiles and redaction; this skill owns the poll shape,
the dedupe and the ntfy contract.

## Credential: C3, and only C3

The GitHub Notifications API rejects fine-grained tokens with a documented
403. Diagnose it by the token prefix: `github_pat_` (fine-grained) fails,
`ghp_` (classic) works. The narrowest working credential is a **classic PAT
with the `notifications` scope only**.

| Property | Value |
|---|---|
| Scope | `notifications` — nothing else |
| Storage | OpenBao → env (`GH_TOKEN`), never a file in the repo |
| TTL | 90 days, plus an expiry-header check on every poll |
| Profile | the agent profile (`GH_CONFIG_DIR=~/.config/gh-agent`) |

The human OAuth login cannot replace it: OAuth app tokens do not carry a
user's notifications.

The `gh-harness` wrapper **refuses** an env token combined with the human
profile — that is the guard that keeps a C3 token from silently acting as
the human account. Poll with the agent profile, and note that the agent
profile must OWN a `hosts.yml` entry for `github.com`: an empty profile dir
is not isolation, because with `GH_HOST` set `gh` falls back to the OS
keyring credential for that host. The wrapper refuses to run in that case
(exit 2) instead of acting as the human account. That guard covers the
**un-materialised** path; once `--credential c3` has put the OpenBao token in
the child's environment and forced the agent profile, there is no keyring
lookup left to guard against.

**The agent path never reads the keyring.** The C3 token lives in OpenBao
and the harness materialises it for the child process, so no `gh` command
reads the Secret Service and no access dialog appears:

```sh
mise run gh:notify:poll -- --credential c3
mise run gh:notify:push -- --credential c3
```

The record is `secret/data/host/agent/gh`, property
`github_notifications_token` (host copy). The in-cluster poller reads the
**workload** copy, projected by ESO from the payload contract — two
records, one rotation ceremony: mint once, write to both.

The class is **always named**, never inherited: `notify-poll` and
`notify-push` default to C3, but naming it keeps the credential visible in
the command and stops a copy-pasted sibling subcommand from silently
inheriting the issue-filer class (C1a), which the Notifications API rejects
with a 403. When the read fails the harness dies naming
`secret/data/host/agent/gh` + `github_notifications_token` — it never falls
back to the keyring.

## Poll it

```sh
mise run gh:notify:poll -- --credential c3
```

or directly:

```sh
scripts/gh-harness.sh --credential c3 notify-poll --since 2026-10-01T00:00:00Z
```

Output is one line per **new** thread:

```
<thread id>\t<updated_at>
```

plus a `# token-expiry: ...` and a `# new notifications: N` line on stderr.

Options:

| Option | Meaning |
|---|---|
| `--since ISO8601` | only threads updated after the timestamp |
| `--state-file PATH` | dedupe state file (default: `$XDG_STATE_HOME/gh-harness/notify-seen.tsv`) |

## Push to ntfy

```sh
NTFY_URL=https://ntfy.sh/<long-random-topic> mise run gh:notify:push -- --credential c3
```

Each NEW thread becomes one ntfy message on that topic: `Title` is the
notification subject, `Tags: github`, `Click` is the GitHub URL, and the body
carries the repository and the reason. The publish call follows the house
pattern of `scripts/cron-notify.sh` (curl + `Title`/`Priority`/`Tags` headers
+ `-d` body to the topic URL).

The topic URL **is** the access control — a long random topic. It is never
printed, never logged and never written to the dedupe state file. A missing
`NTFY_URL` is a loud exit 2, never a silent no-op.

If the ntfy POST fails, the thread is already marked as seen (it is not
retried) and the failure is reported on stderr. That is deliberate: a
repeated failure loop would re-notify the same thread forever, and the cron
log plus the stderr line are the alert.

## Dedupe

Dedupe key is **thread id + updated_at**, kept in a TSV state file. A thread
that gets a new comment changes `updated_at` and is therefore re-emitted;
a thread that only changed its read state is not. Without the pair, the
pipeline would either drop real activity or re-notify on every poll.

The state file is runtime state, not repo content: it lives under
`$XDG_STATE_HOME` (default `~/.local/state/gh-harness/`).

## Token expiry check

Every poll reads the response headers. When an expiry header is present the
wrapper reports it on stderr; when it is absent it says so explicitly
instead of pretending the token is fresh. A missing header is a warning,
not a failure — the poll itself may still be valid. Alert on a missing
header: it usually means the credential is not the expected PAT.

## ntfy topic contract

The poller publishes through the house ntfy lane; it never invents a topic.

- **Host cron lane** (where this poller runs): one shared topic for all
  host cron jobs, configured at runtime as `NTFY_URL` and never committed.
  Failures and findings go through `scripts/cron-notify.sh`, which is the
  house wrapper (silent on success, loud on failure).
- **Cluster lane**: the `athanor-critical` / `athanor-system` /
  `athanor-services` topics are owned by the VMAlertmanager lane and the
  registry in `docs/guides/observability-stack.md`. Do not publish into
  them from a host job.
- One topic per **consumer class**, never one per alert or per producer.
  Publishing into a topic you do not own breaks the ACL model (one ntfy user
  and one access token per producer) owned by the alerts-pipeline tracker
  (`odd/tasks/fix-alerts-pipeline/tasks`).

Notification payloads carry the thread title and the issue/PR URL, so a
reader can act without opening GitHub. Never include a token, a token
prefix or a private URL fragment in a payload.

## Cron shape

```sh
# crontab (runtime config, never committed)
NTFY_URL=https://ntfy.sh/<long-random-topic>
*/15 * * * * /home/aner/workspaces/homelab/scripts/cron-notify.sh gh-notify-push -- /home/aner/workspaces/homelab/mise/tasks/system/gh-notify-push --credential c3 >> ~/.local/state/gh-notify-push.log 2>&1
```

`cron-notify.sh` wraps the push so a failed run is loud on the same topic.
The in-cluster CronJob form (a Kubernetes CronJob reading the C3 token from
OpenBao) is a separate work unit: it lives in `apps/` and is not part of
this skill.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| 403 from `gh api notifications` | the token is fine-grained (`github_pat_`); use a classic PAT with `notifications` scope (C3) |
| 401 | the env var name is wrong, or `GITHUB_TOKEN` shadowed `GH_TOKEN`; set exactly one |
| `gh-harness: refusing to run: an env token ... human profile` | the poll was started on the human profile; use `GH_CONFIG_DIR=~/.config/gh-agent` |
| a KeePassXC dialog appears during a poll | the poll bypassed the harness and `gh` fell back to the keyring. Re-run it as `mise run gh:notify:poll -- --credential c3` |
| `notify-push requires NTFY_URL` | the topic URL is missing — a run with nowhere to push would fail silently; export it in the crontab |
| `ntfy POST failed for thread <id>` | the thread is already marked as seen and is NOT retried; the stderr line is the alert |
| no output, no error | every thread was already seen — check the state file, and use `--since` to widen the window |
| `# token-expiry: no expiry header` | the credential is not the expected PAT — re-provision C3 and re-check |
| the same notification arrives twice | the state file was reset or the poll ran with a different `--state-file` |

## References

- `docs/conventions/github-cli-standard.md` — §2 (C3), §5 (capability map).
- `docs/conventions/watcher-scripts.md` — the house watcher-script standard.
- `docs/guides/observability-stack.md` — the topic registry.
- `odd/tasks/fix-alerts-pipeline/tasks` — the ntfy topics/ACL/token standard
  (in flight; the poller follows it once it lands).
- `scripts/cron-notify.sh` — the ntfy push wrapper for host cron jobs.
- `scripts/gh-harness.sh` — the `notify-poll` wrapper.
- `.agents/skills/gh-core/SKILL.md` — profiles and credential classes.
