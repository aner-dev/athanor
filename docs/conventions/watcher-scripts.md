# Watcher Scripts Standard

Workstation-side watchers poll external state the cluster cannot see (upstream
issues, expiries, outside endpoints) and push transitions to ntfy. They are
reporters, never gates: no watcher mutates the cluster, and no revert or
remediation is ever automated. Reference implementation:
`scripts/check-upstream-49297.sh`.

## Contract (every watcher follows it)

1. **Report-only.** Stdout report, exit codes below. The human decides.
2. **`--cron` quiet mode.** Silent on steady state; loud only on a watched
   transition or when the upstream source itself is unreachable. If cron is
   quiet, the week was green — that silence is the feature.
3. **State file for transitions.** Last-seen state under
   `${XDG_STATE_HOME:-~/.local/state}/<name>.state`. Alert once per
   transition, then go quiet again. State files are runtime data, never
   committed.
4. **Push endpoint mandatory for scheduled runs.** `NTFY_URL` (topic URL) is
   required in `--cron` mode; the script exits 2 without it. A scheduled run
   with nowhere to push fails silently — the exact failure watchers exist to
   prevent. Topic URLs are runtime config — the cron environment for a single
   endpoint, a 0600 env file for several — never repo content: a topic URL
   *with auth* is a capability, while an external relay name is a rotatable
   identifier (see Topic rotation, below).
5. **Exit codes.** `0` = check completed (any verdict, including "stays");
   `2` = state could not be determined (source unreachable, unparsable, or
   misconfigured). Cron logs stay empty on green weeks by construction.
6. **No secrets in repo.** Names of env vars in code, values only in the
   runtime environment.

## Alert-path independence

The alert must travel a path independent of the failure domain being
watched. A gateway-outage watcher that alerts through the gateway is broken
by design. Consequences:

- Watchers of cluster health push to an **external** sink (e.g. ntfy.sh with
  an unguessable topic), never to the in-cluster ntfy behind the Gateway.
- The in-cluster ntfy (`ntfy.ntfy.svc`) stays the sink for in-cluster events
  (Flux notification-controller, Alertmanager). The two planes do not cross.
- Earned 2026-11-06: a proposal for the Gateway-outage guard pointed at
  `ntfy.athanor.local` — the in-cluster sink, behind the Gateway. This section
  is what caught it. The test is the sentence, not the diagram: *if the sink is
  reachable only through the thing being watched, the alert is a diary entry.*

## Topics

One topic per source, namespaced: `homelab-upstream-*`, `homelab-certs-*`,
and so on. Unpredictable names; auth where the server supports it.

### Topic rotation, split by plane

Two planes carry these topics, and a name on one is **not the same kind of
secret as a name on the other**, so they do not share one ritual.

**Owner ruling (2026-11-27):** a topic name on the **external relay**
(`ntfy.sh`, no authentication, non-sensitive payloads) is a **rotatable
identifier**, not a MATERIAL capability — an agent may mint it. A name on the
**self-hosted broker** (`ntfy.athanor.local`, ACLs, tokens) stays a **MATERIAL
capability**, and minting there stays human hands. The MATERIAL boundary did
not move: it still covers the broker's ACLs, every ntfy token, passwords and
key material (`.agents/skills/ntfy/SKILL.md`). Only the *rotation* differs.

| | Broker plane (`ntfy.athanor.local`) | External relay plane (`ntfy.sh`) |
|---|---|---|
| Auth | ACL + token per actor | none |
| Payload | cluster-side alert content | public upstream thread titles + URLs, never a secret |
| A leaked name costs | access to the cluster's alert data | unsolicited messages on a report-only topic |
| Who mints | **human hands only** | **the agent may mint** |
| Remedy | token rotation runbook (ntfy-topics-and-auth §5) | re-mint + resubscribe, cheap |

Neither column collides with the two rules that read like they forbid this:

- **"Never invent a topic"** (`.agents/skills/ntfy/SKILL.md`) governs the five
  **self-hosted** topics. Untouched: the self-hosted surface still grows only
  through the [`ntfy-topics-and-auth`](ntfy-topics-and-auth.md) §4 runbook, with
  an ACL in SOPS and both registry tables.
- **Alerts pipeline §0** (*one topic per consumer class*) routes the
  **self-hosted** four (`athanor-critical`, `-system`, `-services`, `-flux`).
  An external watcher sink is not a consumer class and never becomes one.

#### (a) Broker plane, with auth — the human ritual, unchanged

Minting and subscribing are human hands, never agent output: the topic is a
capability from birth, so it must never travel through chat, tickets, or
commits. Names, ACLs and tokens follow
[`ntfy-topics-and-auth`](ntfy-topics-and-auth.md) §1/§4. The handoff file is
runtime data under XDG state, namespaced per job, with a `.new` suffix meaning
"minted, not yet subscribed":

```sh
openssl rand -hex 16 > ~/.local/state/<job>.topic.new   # e.g. cilium-pre-mangle-guard.topic.new
chmod 600 ~/.local/state/<job>.topic.new
```

Then, in order: one `cat` with human eyes → type into the reader (ntfy
app "add a topic") → install into `/etc/<job>.env` with stdout silenced
(`... | sudo tee /etc/<job>.env >/dev/null`, never bare `tee`) → verify by
effect (a real transition, e.g. remove+converge, observed on the reader
itself) → `rm` the handoff file. The `.new` file must never be committed
(state dir, not repo), never pasted, and never reused: one rotation, one
file, one deletion. A generic name (`ntfy-topic.new`) collides at two jobs;
the `<job>.topic.new` form is the convention. Installing the entry under
`/etc/cron.d` and logging into the reader are human steps.

#### (b) External relay plane, no auth — the agent may mint

An external watcher sink lives on `ntfy.sh` with **no authentication**, so the
name is the whole access control — and it is an identifier, not a credential.
The agent mints it with a redirect, so the value never reaches stdout, the
transcript, or the repo:

```sh
state="${XDG_STATE_HOME:-$HOME/.local/state}"
( umask 077
  openssl rand -hex 16 > "$state/upstream-threads.github.topic.new"
  printf 'NTFY_URL=https://ntfy.sh/homelab-upstream-github-%s\n' \
    "$(cat "$state/upstream-threads.github.topic.new")" > "$state/upstream-threads.env"
)
```

- `umask 077` before the first write is what makes the files 0600 from birth;
  a `chmod 600` afterwards is the belt for a file that already existed
  (`stat -c '%a' <file>` → `600`).
- `<job>.<lane>.topic.new` reuses the broker plane's namespaced handoff
  convention. `upstream-threads.env` is a **committed path, never committed
  values**: the cron template ships the path, this disk holds the URLs.
- The human subscribes **on-device from their own `cat`** of that file. The
  agent never prints it; an agent-side `cat` is exactly the leak this shape
  avoids.
- Rotation is **re-mint + resubscribe**: mint a new name into the same file,
  the human re-adds it on the device. Nothing else to update — and that
  cheapness is why an agent may mint this name in the first place.

#### First run — status code here, delivery on the device

The agent may verify reachability, and **only by status code**: ntfy answers a
publish with the message metadata, `topic` included, so printing the response
body re-leaks the very name it was checking.

```sh
state="${XDG_STATE_HOME:-$HOME/.local/state}"
( . "$state/upstream-threads.env"
  curl -sS -o /dev/null -w '%{http_code}\n' -d 'watcher first-run probe' "$NTFY_URL" )   # 200
grep -c '^NTFY_URL=https://ntfy.sh/homelab-upstream-github-' "$state/upstream-threads.env" # 1
```

`-o /dev/null` plus `-w '%{http_code}'` is the whole contract: no `-i`, no
`--verbose`, no body. Delivery is confirmed **by the human on the device** (the
message arrived), never by a second read of the endpoint. Installing the cron
entry — and anything under `/etc/cron.d` — stays a human `doas` step.

## Scheduling

Workstation cron against the long-lived checkout, never a worktree and never
in-cluster (a CronJob couples the alert to the thing being watched). Weekly
is the default cadence; daily only while an event is actively unfolding.
Monday 11:00 local is the house slot for weekly watchers.

## Documentation contract

No ADR governs this standard (there is no contested architectural decision
here — just a quality bar). Instead, every doc written under it MUST answer,
with file:line or live evidence: WHICH integrations exist, HOW each one is
wired, and WHY that sink survives the failure domain it watches. A doc that
cannot answer all three does not merge. The content itself is authored from
the curated context the executing worker gathers (live topics, ACLs, cron
lines) — the contract specifies the questions, never pre-writes answers.

## Cron jobs (the other half of host alerting)

Watchers poll external state; cron jobs DO things (backups, syncs, the
watchers themselves). Both halves share one rule: green runs stay silent,
failures push. `scripts/cron-notify.sh` is the wrapper:

```cron
NTFY_URL=https://ntfy.sh/<homelab-cron-topic>
0 2 * * * /home/aner/workspaces/homelab/scripts/cron-notify.sh backup -- restic backup >> /home/aner/.local/state/cron-backup.log 2>&1
```

One shared `homelab-cron` topic (per-job Title/Tags, no subscription
fatigue), `NTFY_URL` mandatory, original exit codes preserved, last 25 lines
of output in the push. No MAILTO, no mail server, no new dependencies —
upstream documents the same idea as inline `&& curl || curl` chains.
Do NOT wrap the watchers themselves in it (they already post; double push).

### When the job escalates, the environment does not survive

`doas` (and `sudo`) reset the environment, so `NTFY_URL` exported in the cron
entry never reaches a job that crosses the privilege boundary. The push then
fails, or worse, the script's "endpoint missing" branch turns the alert into a
log line nobody reads — the failure rule 4 exists to prevent. An escalated job
must read its endpoint from a file it opens as root:

```cron
* * * * * aner doas -n /usr/local/sbin/<job> converge >> /home/aner/.local/state/<job>.log 2>&1
```

with `NTFY_URL=` living in `/etc/<job>.env` (root:root 0600), read by the
script itself. A job that stays in the user's context keeps using the cron.d
`NTFY_URL=` line above. Same topic either way; only the delivery differs.

### Two endpoints mean a file, not a longer line

A single user-context endpoint may ride in the cron line. As soon as a job needs
**two** (one topic per source), the line would carry two assignments — a paste
hazard, and a reinstall every time a relay name is re-minted. Put the endpoints
in a 0600 runtime file instead and let the line source it:

```cron
0 11 * * 1 aner sh -c 'set -a; f="${XDG_STATE_HOME:-$HOME/.local/state}/<job>.env"; if [ -r "$f" ]; then . "$f"; else echo "ERROR: endpoints file not readable: $f" >&2; fi; exec /home/aner/workspaces/homelab/scripts/<job>.sh --cron' >> /home/aner/.local/state/<job>.log 2>&1
```

`set -a` is load-bearing: `.` assigns shell variables, and without it the child
script inherits nothing. The line carries the **path**; the file carries the
values (mint shape in §Topic rotation (b)). Its existence is not checked by
control flow — the script's own "endpoint missing → exit 2" guard is the
fail-loud mechanism, so a missing file lands as an ERROR line in the job's log
rather than a silent green run. `scripts/cron/upstream-threads.cron` is the
reference instance.

### Install the entry, don't paste it

A cron entry is long enough that an editor wraps it, and a wrapped paste
becomes two entries — one of which silently does nothing. Measured on this host
2026-11-06: `~/.local/state/cilium-49297.log` line 1 is
`crontab: invalid option -- '-'`, the tail of a watcher line split by a paste.

So the entry is a versioned file, installed with one short command:

- `/etc/cron.d/<name>` form (carries the user field) for anything that runs as
  a specific user; installed **without** a dotted suffix — cronie skips dotted
  filenames in `/etc/cron.d`.
- The target is an installed path (`/usr/local/sbin/...`), not a worktree path:
  a cron entry that outlives a branch switch must not depend on the checkout
  that happens to exist today.

### Verify without echoing the endpoint

ntfy answers a publish with the message metadata, `topic` included. A
verification command that prints the response therefore leaks the capability it
was checking — the same class as printing a `Secret`'s `.data`. Check the shape,
not the value. Escalated job, `/etc/<job>.env`:

```sh
doas grep -c '^NTFY_URL=https://ntfy.sh/' /etc/<job>.env     # 1
doas sh -c '. /etc/<job>.env; curl -sS -o /dev/null -w "%{http_code}\n" -d test "$NTFY_URL"'
```

User-context job, 0600 runtime env file — same two checks without `doas`
(shape of the file and status of a publish); the first-run form with its
expected outputs is in §Topic rotation (b):

```sh
env_file="${XDG_STATE_HOME:-$HOME/.local/state}/<job>.env"
grep -c '^NTFY_URL=https://ntfy.sh/' "$env_file"                                    # 1 per endpoint
( . "$env_file"; curl -sS -o /dev/null -w '%{http_code}\n' -d test "$NTFY_URL" )    # 200
```

No `-i`, no `--verbose`, no body — the response echoes the topic.

## Placement

Watchers live next to what they watch (this repo, `scripts/` + a mise task)
until they earn their own home. Split trigger for `~/sysadmin`: three or
more watchers, a shared library, or a secret-store the cluster repo must not
see. Until then, no new repo for a cron line.
