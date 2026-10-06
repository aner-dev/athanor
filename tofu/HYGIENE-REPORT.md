# Tofu Hygiene Report (read-only)

Date: 2026-10-06 · Branch: `refine/tofu` · Scope: report + docs commit only.
Method: read-only. No `init`, no providers fetched, no network/creds touched,
no `apply`/`destroy`/state-push/state-pull, no live Vault edits, no secret values read.

## Modules checked

- `tofu/openbao/base`
- `tofu/openbao/production`
- `tofu/flux-bootstrap/base`
- `tofu/flux-bootstrap/production`
- `tofu/codeberg-recovery/base`

## Backend / state inventory (re-confirmed: none)

Commands (workdir repo root):

- `rg -n "backend\\s" tofu/ --glob '*.tf'` → only `vault_auth_backend.*.path`
  resource arguments (e.g. `tofu/openbao/base/engines.tf:24`,
  `tofu/openbao/base/auth_kubernetes.tf:7,21`,
  `tofu/openbao/base/auth_jwt_oidc.tf:5,18`,
  `tofu/openbao/base/pki.tf:26,39,49,58,65,74,82,101,119,190`). No `terraform.backend` blocks.
- `rg -n 'backend\\s*"' tofu/ --glob '*.tf'` → only `vault_auth_backend`
  resource types (`tofu/openbao/base/engines.tf:17,32`). No backend blocks.
- `fd backend tofu/` → no output. No `backend.tf` anywhere.
- `fd -t f tfstate tofu/` → no output. No tfstate in repo.
- `fd -i staging tofu/` → no output. Orphan staging module gone (Tasks A/B).
- `fd -i forgejo tofu/` (files) → no dedicated example/staging module;
  remaining `forgejo` hits are live references (see below), not dead code.

## Per-module checks (OpenTofu v1.11.4)

| Module | `fmt -check` | `validate` | `plan` |
|---|---|---|---|
| `tofu/openbao/base` | pass (exit 0, no diff) | blocked — missing providers, `tofu init` required (exit 1); init NOT run | blocked — init + creds + state required; NOT attempted |
| `tofu/openbao/production` | pass (exit 0, no diff) | blocked — `module "base"` not installed, `tofu init` required (main.tf:3, exit 1); init NOT run | blocked — same reason; NOT attempted |
| `tofu/flux-bootstrap/base` | pass (exit 0, no diff) | blocked — `module "flux_operator_bootstrap"` not installed (main.tf:28, exit 1); init NOT run | blocked — same reason; NOT attempted |
| `tofu/flux-bootstrap/production` | pass (exit 0, no diff) | blocked — `module "flux_bootstrap"` not installed (main.tf:1, exit 1); init NOT run | blocked — same reason; NOT attempted |
| `tofu/codeberg-recovery/base` | pass (exit 0, no diff) | blocked — `module "flux_operator_recovery"` not installed (main.tf:26, exit 1); init NOT run | blocked — same reason; NOT attempted |

Init state: no `.terraform/` dir in any module. `.terraform.lock.hcl`
present only in `tofu/openbao/production` and
`tofu/flux-bootstrap/production` (stale relative to this worktree — no
installed modules). Nothing was installed or fetched.

## Record-only items (observed, NOT fixed)

1. Placeholder domain / JWT audiences — DEFERRED (headscale scope), OUT:
   - `tofu/openbao/base/auth_jwt_oidc.tf:9` — `bound_audiences = ["openbao-client-id"]`
   - `tofu/openbao/base/auth_jwt_oidc.tf:11` — `allowed_redirect_uris = ["https://openbao.yourdomain.com/..."]`
   - `tofu/openbao/base/auth_jwt_oidc.tf:21` — `bound_audiences = ["https://openbao.yourdomain.com"]`
2. Forgejo provider skew `1.5.0`-vs-`1.5.1` → RESOLVED in Task B.
   `rg -n "1\\.5\\.[01]" tofu/` → no hits. Current pin consistent:
   `tofu/flux-bootstrap/base/versions.tf:11-14` and
   `tofu/flux-bootstrap/production/versions.tf:11-14` both
   `svalabs/forgejo ~> 1.6.0`; production lock pins `1.6.1`.
   Remaining `forgejo` references are live (deploy-key wiring, CI JWT role),
   not dead code.
3. Provider version skews — FOLLOW-UPS, not fixed here:
   - `kubernetes`: `~> 2.25.0` (`tofu/openbao/base/versions.tf:10-13`,
     `tofu/openbao/production/versions.tf:10-13`) vs `~> 3.2.1`
     (`tofu/flux-bootstrap/*/versions.tf`, `tofu/codeberg-recovery/base/versions.tf:15-18`).
   - `helm` source: `opentofu/helm` pinned `3.2.0`
     (`tofu/openbao/*/versions.tf:22-25`) vs `hashicorp/helm ~> 3.2.0`
     (flux-bootstrap + codeberg-recovery).
   - `gitea`: `~> 0.7.0` (`tofu/openbao/*/versions.tf:14-17`, production
     lock pins `0.7.0`) vs `~> 0.8.0`
     (`tofu/codeberg-recovery/base/versions.tf:10-13`).

## Explicitly OUT (untouched, noted only)

- `tofu/openbao/base/transit_autonseal.tf` — not read, not edited.
- Any live Vault content edits — none made.
- Any `apply` / `destroy` / state-push / state-pull — none run.
- Secret values (SOPS/Teller `*secret*`/`*credential*`/`*key*`) — not read.
- `AGENTS.md`, `opencode.json` — untouched.
- `odd/tasks/refactor-tofu.md` — NOT extended by this task (one-place rule).

## Follow-ups (separate tracks, NOT done here)

- [ ] Align `kubernetes` provider major (`2.25.x` vs `3.2.x`) across modules.
- [ ] Align `helm` provider source (`opentofu/helm` vs `hashicorp/helm`).
- [ ] Align `gitea` provider (`0.7.x` vs `0.8.x`).
- [ ] Replace `yourdomain.com` placeholders + finalize `bound_audiences`
      (JWT/OIDC track, headscale scope).
- [ ] `init` + `validate` + read-only `plan` per module once network/creds
      track is authorized (state writes are a different track).

## Confirmation

Fixes were NOT applied. All `fmt` clean; all `validate`/`plan` honestly
blocked on `init`/creds and left blocked. No live changes made.
