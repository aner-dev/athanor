# Handoff T9 — the Forgejo HTTP gap in the harness

Date: 2026-11-11. Route: inline (parent), lane `L2-L3 local` for the docs, plus a code fix
in `scripts/gt-forgejo.sh` with its offline test.

## What the failure looked like

Creating PR #379 failed twice before it worked, and both failures were harness gaps rather
than infrastructure:

1. `mise run gt:agent -- gt pr create …` — a leading `gt` makes the wrapper read the whole
   argv as a subcommand path, inject nothing, and let the real CLI emit `unknown flag:
   --head`. The wrapper's own warning ("Put the subcommand first, e.g. 'gt-forgejo issue
   list'") did not name the actual mistake.
2. `https://forgejo.athanor.local/api/v1/version` returned **503** while `git push` over
   `ssh://…:2222` worked in the same minute, with `forgejo-forgejo-*` at `1/1 Running,
   0 restarts`. Nothing in the skills said what that pair means.

## What landed

- `scripts/gt-forgejo.sh`: a leading `gt` is refused with `exit 2` and a message that names
  the correct form. Behavior change is confined to the error path that previously produced a
  confusing second error.
- `tests/scripts/test-gt-forgejo-wrapper.sh`: case **A11** asserts exit 2, that gt is never
  invoked, and that the message names the fix. Suite: **28 pass / 0 fail**, including the D1
  falsability case.
- `.agents/skills/gt-pr-workflow/SKILL.md`: a "When the HTTP edge is down" section with the
  measured fingerprints — SSH-OK + HTTP-5xx isolates the gateway→pod leg; 503 = no healthy
  upstream (the documented ~60 s EDS settling window after a cilium restart); 403 in ~9 ms =
  something answered (authorization, not outage); 404 on `http://` = the route is TLS-only.
- It also states plainly that **no verified fallback exists** for `gt pr create` during a
  real HTTP outage: the branch survives on the remote, so the only lost unit is the PR object.

## What was NOT done, on purpose

No ClusterIP `--host` workaround was documented: it was never verified for `gt`, and writing
an unverified recipe into a skill is how a harness teaches a false path. The gap is recorded
as open instead. The OpenBao port-forward prerequisite *was* verified by effect
(`kubectl -n openbao port-forward svc/openbao-openbao 8200:8200`, `bao=200`, then the read
succeeded).
