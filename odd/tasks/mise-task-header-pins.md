# Feature: Pin task-header selectors + commit mise.toml additions

**Route:** direct inline (sequential single-file/group edits; prior delegation failure disclosed in phase-1 tracker).
**Authorized by:** user 2026-10-03 ("aplica los otros pasos que creas correspondientes" + "arreglalo/trabajalo vos tambien y commiteá" for mise.toml).
**TDD:** disabled (config-only). Checks: `mise lock`, `mise install --locked` (project tools), `MISE_SAFE=1 mise lock --bump --dry-run --json`, `git status --porcelain`.
**Delivery strategy:** `single-pr` — 4 small work-unit commits (mise.toml declaration, header pins, relock, convention extension). No 400-line risk (largest is mechanical lock regen).
**Scope constraint:** sequential inline. No parallel writers. Stay inside repo. Global `~/.config/mise/config.toml` read-only. AGENTS.md + opencode.json diffs are the user's — DO NOT TOUCH (rationale session later).

## Objective

Eliminate all repo-sourced `latest` selectors so the lockfile carries zero floating versions from this repo. Commit the user's uncommitted `mise.toml` tool additions so declaration and lock are consistent.

## Correction (verified 2026-10-03)

`mise.toml` contains ZERO `latest` selectors (all exact pins + `kubectl="1.35"` partial). The floating selectors live in task headers:
- `mise/tasks/cluster/rotate-unseal` line 4: `sops="latest", age="latest", kubectl="latest"`
- `mise/tasks/cluster/podman-login-forgejo` line 4: `podman="latest"`
Plus the global config (out of scope).

## Checklist

- [x] P1 — Commit `mise.toml` (e24a391).
- [x] P2 — Pin headers (1da2b4b).
- [x] P3 — Delete + regenerate lock (00dc6aa: 30 entries, linux-x64 only, zero `latest`).
- [x] P4 — Convention doc task-header rule (d308970).

## Acceptance criteria

- `grep latest` in mise.toml + task headers → zero (excluding comments/URLs).
- Lock: 30 `[[tools.*]]` entries, no `specifiers = ["latest"]`, only `platforms.linux-x64`.
- Dry-run JSON: 0 entries. Project tools install OK (global-config exit-1 unchanged, pre-existing).
- 4 separate commits, each staging only its files.

## Progress

- 2026-10-03: verified mise.toml (no latest), headers read, mise.toml diff confirmed (+2 exact pins only).
