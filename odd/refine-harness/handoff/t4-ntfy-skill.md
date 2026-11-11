# Handoff T4 — skill `ntfy` (agentic usage guide)

Date: 2026-11-11. Route: delegated writer (`gentle-ai-worker`), lane `L2-L3 local` for the
artifact + read-only live verification authorized by the owner (L4).

- New `.agents/skills/ntfy/SKILL.md`, 267 lines, single file (no `references/`: the deep
  content already lives in `docs/conventions/ntfy-topics-and-auth.md` and
  `apps/observability/ntfy/base/README.md`, referenced not duplicated).
- Sections: Activation Contract, Hard Rules, Access (the CLI lives in the pod), Read-only
  vs mutating, Diagnosis without printing MATERIAL, Topic routing, Verification by effect,
  Decision Gates, Execution Steps, Output Contract, References.
- Covers S2 clause by clause: CLI admin (`user list|access`, `token`, `tier`); the 4 fixed
  topics plus `mise run ntfy:topics`; `token list` as MATERIAL; verification by effect with
  the measured baseline.

## Measured, read-only (`kubectl`, context `athanor`)

- `kubectl -n ntfy get deploy` → `ntfy 1/1` (age 19d); containers → `main` (single), so the
  `-c main` in the skill is real.
- `exec deploy/ntfy -c main -- ntfy --version` → `2.31.0` (matches `helm-release.yaml`
  `tag: v2.31.0`).
- `ntfy user list` → 4 users + anonymous: `aner` (admin), `flux-producer` (`wo
  athanor-flux`), `phone` (`ro` ×4 topics), `vma-producer` (`wo` ×3).
- `ntfy access` → byte-identical to `user list`; `ntfy access phone` → its 4 read-only
  grants.
- `ntfy tier list` → empty, exit 0 (every user `tier: none`).
- **Trap found and documented:** `ntfy user access` is not a command — `No help topic for
  'access'`, exit 3. The valid forms are `ntfy access` and `ntfy access <user>`.
- `wget -qO- 127.0.0.1:8080/v1/health` → `{"healthy":true,"role":"active"}`;
  `/metrics` → `200` anonymously, which matches the scrape-service allowing no credentials.
- Never run, by contract: `ntfy token list`, any token/password read, any mutation.

## Checks

`bash scripts/check-vocabulary.sh` → exit 0, `0 NEW forbidden-alias hits`.
Frontmatter parses as YAML (`yq` exit 0).

## Residual risk recorded

`user hash`, `user reset-pass`, `access --reset` and `token remove` semantics come from
in-pod `--help` text only — executing them would print MATERIAL or mutate, so they were
not observed. A workstation `ntfy` binary exists (2.37.2, not pinned in this repo):
the skill documents it as a trap instead of claiming "no local binary".
