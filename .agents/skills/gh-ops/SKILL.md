---
name: gh-ops
description: GitHub CLI operations for the homelab mirror workflow. Use when pushing to github mirrors, filing upstream issues, calling gh api, or debugging gh auth from agent shells. GitHub is mirror-only; Forgejo is canonical.
---

# GitHub Ops (Mirror-Only)

GitHub remotes are mirrors and upstream-issue trackers. Feature work, PRs, and reviews live on Forgejo (`tea-core`, `tea-pr-workflow`). This skill covers the gh CLI boundary only.

## Remotes (verified)

- `forgejo` — canonical (SSH). All feature pushes and PRs go here.
- `github` (`aner/homelab`) and `github-backup` (`aner-dev/homelab`) — mirrors, SSH. Push mirror only, never feature branches, never PRs.
- `origin` (`codeberg.org/aner/homelab`) — mirror. Same prohibitions.
- Mirror push uses SSH keys, NOT `gh` auth. Do not conflate the two: token scopes below govern API operations only.

## Auth Model

- Daily driver: `gh auth login` (OAuth, credential store). Agents reuse it read-only via prefix — never re-login from an agent shell.
- Agent prefix (mandatory in sandboxes): `GH_CONFIG_DIR=/home/aner/.config/gh gh ...`. Agent runtimes isolate `XDG_CONFIG_HOME`, so bare `gh` sees no login. Never duplicate `hosts.yml` elsewhere (rotation drift).
- Mirror-only PAT: fine-grained, single repo, Contents read/write, short expiry, used per-command via `GH_TOKEN`. Never via `gh auth login --with-token` (overwrites the daily login). Never paste tokens into chat, files, or transcripts.
- Headless gotchas: system keyring is invisible to agent shells; device/browser flows hang without a usable browser. Deterministic path is `--with-token --insecure-storage` with a classic PAT, completed once, then delete the token file.

## Scope Recipes

- Mirror ops: fine-grained Contents read/write on the mirror repo only.
- Upstream issues/comments: daily OAuth (or classic with `repo`) on the TARGET repo, never the mirror.
- GitHub Notifications API: classic PAT ONLY (`notifications` scope suffices; thread payload carries title+URL). Fine-grained tokens get a documented 403 — diagnosed by the `github_pat_` vs `ghp_` prefix. Proven live 2026-10-16.

## Issue Flow

- Draft with the `report` skill format (Summary, Environment, Reproduction, Expected, Actual, Additional Context). Never publish without explicit user confirmation of repo + title + body.
- Verify repo identity from the returned URL: renames redirect silently (`sst/opencode` lands on `anomalyco/opencode`, issue #56102). If the URL owner differs from `--repo`, record the real home.

## Forbidden

- PRs, reviews, or feature pushes against `github`, `github-backup`, or `origin`.
- `gh auth login --with-token` with the mirror PAT. Hand-editing `hosts.yml`.
- Fishing tokens out of `~/.config/gh/` or the keyring into transcripts.

## Pointers (not duplicated)

- `gh skill` is a skill PACKAGE MANAGER (install/publish agent skills), not an operator skill. Do not confuse the two.
- Notifications poller design (credential, polling headers, ntfy shape) lives in the ntfy ODD tracker ADD-ON, not here.
