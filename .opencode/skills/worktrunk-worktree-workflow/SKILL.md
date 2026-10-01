name: worktree-workflow
description: Create and manage git worktrees with Worktrunk and Herdr. Use when the user asks to create, switch, or merge a worktree.
license: Apache-2.0
metadata:
  author: aner
  version: "0.0.1"
  status: experimental
  tags: "wt,worktrunk"
  adr: ""                           # optional: governing ADR number

---

# Worktree Workflow

## When to use
- User explicitly asks to create a new worktree
- User asks to switch to an existing worktree
- User asks to merge a worktree

## Keybindings and commands
- `herdr plugin action invoke open --plugin worktrunk` — switch/create from default branch
- `herdr plugin action invoke remove --plugin worktrunk` — remove worktree
- `herdr plugin action invoke merge --plugin worktrunk` — merge worktree

## Policy reminder
The orchestrator must NOT run `wt switch` or `wt merge` autonomously.
These are human-only operations. If a task requires a new worktree, ask the user.
