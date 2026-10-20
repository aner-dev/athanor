# Worktrunk Standard

Worktrunk (`wt`, pinned in `mise.toml`) is the ONLY way to create, switch, and
remove worktrees in this repo. Native `git worktree` is not banned, it is just
unsupported: you lose hooks, markers, and the coordination layer below, and no
doc will help you recover them.

## Why persist worktrunk (vs native git worktree)

Native `git worktree` creates directories. Worktrunk adds the lifecycle this
repo's multi-agent workflow depends on:

- **Lifecycle hooks** (`.config/wt.toml`, committed): per-path `mise trust` on
  creation and local L2+L3 gate runs before merge. Git has no hook surface for
  worktree creation.
- **Coordination state**: per-branch markers (`wt config state marker set`) and
  vars so `wt list` shows who runs where. Two orchestrators on overlapping
  paths is a collision — git cannot show it.
- **Review dashboard**: `wt list` with ahead/behind, working diff, and (once
  forge is configured) CI status per branch. `git worktree list` shows paths.
- **Deterministic paths**: the `worktree-path` template keeps sibling-dir
  layout predictable for agents (`{{ repo }}.{{ branch | sanitize }}`).
- **Agent handoffs**: `wt switch --create -x <cli> -- '<task>'` spawns a
  worktree with background agent context in one command.

That is the whole justification: git manages trees, worktrunk manages the
fleet. Without it we would reimplement hooks and state in shell scripts.

## Adopted capabilities

| Capability | Config | Why |
|---|---|---|
| `pre-start` mise trust | `.config/wt.toml` | New worktree = new path = trust required before any tool resolves. Blocking, cheap, zero risk. |
| `pre-merge` L2+L3 gates | `.config/wt.toml` | Same scripts CI runs as GATE (`validate-kustomize.sh`, `validate-kubeconform.sh`). Local fail-fast before the tea PR; also runnable via `wt hook pre-merge`. |
| Commit style append | **NOT adopted** — see the drift note below | `[commit.generation]` needs a user-level `command`; the project file can only carry `template-append`, which is inert without it. No `command` is configured on this machine, so nothing is shared today. Revisit only if commit generation is ever turned on. |
| Markers + vars | convention only (`branch-worktree-naming.md`) | Owner/environment per branch for parallel-agent coordination. Stale markers survive killed agents — `wt config state marker clear` removes them; any CLI driving the three lifecycle commands gets 🤖/💬 with no plugin installed. |
| `wt list` dashboard | convention only | Ahead/behind + working diff today; CI column after forge evaluation below. |

## Hook drift: absent 2026-10-02 → 2026-10-20 (recorded, corrected)

This file documented `pre-start`, `pre-merge` and `commit.generation` as adopted
from 2026-10-13, and `worktree-workflow.md` told agents to run `wt hook pre-merge`
as the local pre-PR gate. None of it existed. Evidence, verified 2026-10-20:

- `.config/wt.toml` was **0 bytes** at `HEAD`; `wt hook show` reported
  `(none configured)` in both user and project scope.
- **No revision in the file's history ever contained those keys.** All 8 revisions
  return 0 matches for `pre-start|pre-merge|commit.generation`; the file's last
  non-empty version held only `[post-switch] tmux`.
- `b3d26c37`, which emptied the file, is dated **2026-10-02** — eleven days
  *before* the adoption was documented. The claim was never true; it was not a
  regression.

So the local gate had not run for 18 days while two documents asserted it did, and
Engram recorded the adoption as complete. The lesson is the one in
`docs/meta/agentic-learning.md`: **a guardrail asserted in prose is not a guardrail** —
which is why the two hooks below now exist as committed config, and why `wt hook show`
is the verification step rather than a doc read.

`pre-start` and `pre-merge` are now real. `pre-merge` requires a one-time approval
per command (`❯` in `wt hook show`); the human grants it, never an agent, and any
change to a command re-prompts.

## Rejected capabilities (explicit NO)

| Capability | Why not |
|---|---|
| `post-switch` hooks | Runs in BACKGROUND on every switch (create, existing, stay) with output to logs the agent never sees. Nothing to lift in an IaC repo with no dev servers or watchers. `pre-start` covers blocking setup. Revisit only with a foreground-visible use case. |
| `copy-ignored` | Default copies ALL gitignored files, which here means `*.tfstate` (plaintext secrets), `*.tfvars`, and `.openbao_unseal_keys` into every worktree — secret sprawl. No `node_modules`/build caches exist, so the cold start it solves does not exist either. If `tofu init` ever hurts, allowlist `.terraform/` only via `.worktreeinclude`. |
| Dev-server / DB / Caddy / tmux recipes | No runtime, no ports, no databases in this repo. Upstream recipes assume an app server; copying them is cargo-cult. |
| LLM commit command in project config | Upstream only honors `template-append` from the project file. The command stays in user config by design. |
| `wt merge` as default closure | Reserved for trivial single-commit docs exceptions (`branch-worktree-naming.md`). Standard closure is the tea PR flow (`pr-standard.md`); hooks still add value via `wt hook pre-merge`. |

## Security: hooks are local CI

Project hooks execute committed shell commands on every workstation and agent
that creates, merges, or removes a worktree. Threat model = CI workflow:

- Changes to `.config/wt.toml` review with CI rigor. Whoever merges to `main`
  runs commands on everyone's next `wt switch`.
- First run prompts for approval; any command change re-prompts
  (`wt config approvals list/add`). Approvals live in user config, never in repo.
- Agents MUST NOT run `approvals add --yes` blindly — only over a reviewed
  diff. An unattended run checks `wt config approvals list --format=json`
  first (`approval_required` stops scheduling).
- Workstations hold SOPS age keys: a malicious hook exfiltrates. This is why
  the adopted set is minimal (trust + read-only validators).

## Human prerequisites (user-level, not in repo)

- `wt config shell install` for the interactive shell — without it `wt switch`
  cannot change directories (a subprocess cannot move the parent shell).
- User config (`wt config create`) for personal paths and LLM command.
- OpenCode plugin (`wt config plugins opencode install`) for automatic
  working/waiting markers; until then markers are set by hand.

## To evaluate (not decided)

- `[forge] platform = "gitea"` + `tea` auth so `wt list --full` shows CI
  status. Blocked on: forgejo hostname carries no `github/gitlab/gitea`
  token (detector currently reads a github mirror as the identifier), and
  unverified `tea` CI-status support. Experiment, do not assume.
- **Hook approvals are keyed by that same detected project identity**, and the
  entries in `~/.config/worktrunk/approvals.toml` are `codeberg.org/aner/homelab`
  and `github.com/aner-dev/homelab` — both MIRRORS, never the canonical
  `forgejo`. So a `pre-merge` approval lands under a mirror's identity: harmless
  today (it is only a key), but it orphans the approval if that mirror remote is
  renamed or removed. Same root cause as the bullet above. Verify with
  `wt config approvals list` before trusting an approval to survive.
- Per-branch `vars` for environment stickiness (e.g. `env=staging`) once two
  long-lived agent lanes actually collide.

## References

- Upstream: `wt hook`, `wt config`, Tips & patterns (worktrunk v0.80.0 docs).
- Local: `branch-worktree-naming.md` (naming + worktree rules),
  `pr-standard.md` (tea PR closure), `testing-and-validation.md` (L2+L3 gates).
