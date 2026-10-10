# TIL: Agentless Git Orientation Replaces Reminder Sessions

## 💡 The Problem
After parallel worktree sprints, answering "where are we / what changed"
via read-only scout subagents cost ~86M tokens in a single session —
for information git reports in milliseconds. Each scout inherits the
parent's giant context, so orientation-by-delegation pays the accumulated
context price once per scout.

## 🛠️ The Solution Command
A single `git orient` alias (chezmoi-managed `~/.config/git/config`):

```bash
git orient   # recent log + HEAD detail + uncommitted diff + per-worktree status
```

Manual equivalent when the alias is unavailable:

```bash
git log --oneline -15 --decorate
git show --stat --oneline HEAD | head -25
git diff --stat HEAD
git worktree list --porcelain | awk '/^worktree /{print $2}' | while read -r w; do echo "-- $w"; git -C "$w" status --short --branch | head -5; done
```

## 🧠 Key Insight
`git log` only sees committed work — the per-worktree `status` loop is what
covers the real multi-worktree case (dirty checkouts scouts were "exploring").
Convention (Engram `pattern/agentless-orientation`): orientation and recall
questions NEVER spawn subagents. Measured replacement: one 86M-token
reminder session → ~0 tokens, same answers.
