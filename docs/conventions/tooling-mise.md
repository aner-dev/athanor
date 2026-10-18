# Mise Tooling Standard

Every developer runs the exact same toolchain: `mise.toml` declares explicit intent, `mise.lock` pins verifiable reality. No enforced lock means no reproducibility.

## Quick path

1. Install exactly what the lockfile pins: `mise install --locked`
2. Update one tool deliberately: `mise upgrade <tool>`
3. Detect drift without changing anything: `MISE_SAFE=1 mise lock --bump --dry-run --json`

## Principle

- `mise.toml` declares **intent** with version selectors.
- `mise.lock` pins **reality**: exact version + checksum + URL + backend + provenance.
- The lockfile is enforced. An unenforced lock is documentation, not reproducibility.

## Selector policy

| Selector | Rule | Example |
|----------|------|---------|
| Exact pin (default) | Use for everything unless an exception below applies. Zero movement without explicit action. | `teller="2.0.7"` |
| `latest` | ONLY for leaf CLIs with no cluster coupling (jq, yq, rg), each with a one-line justification in the PR. Never for infra tools (helm, kubectl, kustomize, tofu, flux, sops, vault). | `jq="latest" # leaf CLI, no cluster coupling` |
| Partial (`"1.35"`) | ONLY with a written justification (e.g. tracking a supported minor line). Prefer exact. | `kubectl="1.35" # tracks supported 1.35 line until cluster upgrade` |

Task file headers (`#MISE tools={...}`) declare selectors too, so the same policy applies to them. Prefer reusing the `mise.toml` selector for the same tool so both resolve into one lock entry (e.g. a task needing the cluster kubectl declares `kubectl="1.35"`, not a second floating version).

## Canonical commands

| Action | Command |
|--------|---------|
| Install per lockfile | `mise install --locked` |
| Install + update lock | `mise upgrade <tool>` |
| Re-resolve without installing | `mise lock --bump [tool]` |
| Detect drift (read-only) | `MISE_SAFE=1 mise lock --bump --dry-run --json` |
| Add tool | `mise use <tool>@<version>` |
| Backend migration | `mise backends switch <tool>` |

## What NOT to do

- No `mise install --bump`: that flag does not exist. Resolution is `mise lock --bump`; installation is `mise install` / `mise upgrade`.
- No manual version edits via `ls-remote` lookups. Declare the selector with `mise use <tool>@<version>` so backend and metadata stay consistent.
- No `lock --bump` in automation without `MISE_SAFE=1`. Un guarded bumps can rewrite the lock as a side effect; detection stays read-only.
- No mise-managed `pi` / `gentle-shell`. Both left mise on 2026-10-14: `gentle-shell` is the bundled
  install under `~/.gentle-shell`, `pi` is an npm-global. When their old shims dangle, mise offers
  `mise use -g npm:gentle-pi@<version>` — that suggestion is the trap, not the fix.
- No abandoned installations. A tool removed from config stays installed, keeps its shims, and
  shows in `mise ls` with an empty config-file column. `mise reshim` does NOT clean those;
  `mise uninstall --all <tool>` does. Mechanism: `docs/til/2026-10-18-mise-shim-fallback-chain.md`.

## Structure example

```toml
[settings]
lockfile = true
lockfile_platforms = ["linux-x64"]

[tools]
teller = "2.0.7"
helm = "3.16.4"
kubectl = "1.35" # tracks supported 1.35 line until cluster upgrade
jq = "1.8.1"
```

- `lockfile = true` makes the lock authoritative.
- `lockfile_platforms = ["linux-x64"]` keeps the lock lean: only the platform we run.
- Local overrides live in `mise.local.toml` (git-ignored); their lock sidecar `mise.local.lock` is git-ignored too. The shared `mise.lock` stays tracked.

## Checklist

- [ ] New tools use exact pins unless the selector table grants an exception with justification.
- [ ] `mise install --locked` passes after any lock change.
- [ ] Drift detection (`MISE_SAFE=1 mise lock --bump --dry-run --json`) shows no unexpected entries.
- [ ] Lock diffs show version changes only when the update was intentional.

## Next step

Phase 2 (separate change) enforces this standard in CI. This document is the contract that enforcement will validate.
