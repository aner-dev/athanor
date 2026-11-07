# ODD: host-credential-provisioning — agents provision credentials under one authorized unlock

**Feature:** `host-credential-provisioning`. **Author:** aner. Branch `feat/host-credential-provisioning` — stacked on `fix/keepassxc-bao-secrets-cli` (`--base=@`) because the standard, the `gt` harness and the findings this feature amends exist only there; parent merges first, then `git rebase --onto forgejo/main <parent> feat/host-credential-provisioning`.
Status: Active. Date: 2026-11-05 (Draft → Active at creation).
Lane: none (host-side scripts + docs; no cluster manifest, no live cluster touched).
Delivery: ask-on-risk. Forecast ~850 authored lines (ADR ~130, `host-mint.sh` ~220, manifest ~40, `host:seed` ~120, lifecycle rewrite ~90, standard/AGENTS/matrix ~140, ceremony skill ~60, 3 TILs ~90). Measured at close of T8: **~2,290 authored lines** (21 files, 2,158 insertions + 134 deletions vs the parent base `7bcfc394`; 17 commits), i.e. ~2× the forecast. After the T9-T12 fix round: **26 commits**, 21 files, 2,362 insertions + 134 deletions = **2,496 authored lines** vs the parent base `7bcfc394` (recomputed 2026-11-05 after the round's last commit, per S9). After T13 (live transport fix, 2026-11-06): **30 commits**, 21 files, 2,418 insertions + 134 deletions = **2,552 authored lines** vs `7bcfc394` (recomputed after the T13 cite commit). After T14 (live response-shape + bootstrap-scope fix, 2026-11-06): **32 commits**, 21 files, 2,454 insertions + 141 deletions = **2,595 authored lines** vs `7bcfc394` (recomputed after the T14 cite commit). — `host-mint.sh` came in at 444 lines and `host-seed.sh` at 353 because the refusal paths are the feature, and the offline proof suite (~420 lines) was not in the forecast at all. That exceeds the ~400 slice by a wide margin, so the chain strategy is chosen by the human at close and recorded here — never assumed. Slice accounting must use `7bcfc394` (the parent), not `main`: this branch is stacked, so a diff against `main` also counts the parent's work.
TDD: OFF. Source: no unit runner for shell/docs in this repo (`tests/` holds smoke and validation manifests, not script unit tests). Verification is by effect against a mock Forgejo API and a mock OpenBao, plus every refusal path; the live instance is not a test target.

### Delivery decision (repaired and proven by T9, 2026-11-05)

**Strategy: `feature-branch-chain` (proposed by the execution session, pending human choice).**
The plan's original line read "human-chosen 2026-11-05", but the independent review
(L17) could not verify that decision from outside the execution session, and this round
does not change it: the human either confirms it in this plan's Log or corrects the line.
Each slice PR targets the previous slice's branch, and they land in order once the parent
(`fix/keepassxc-bao-secrets-cli`) merges; slice 1 targets `forgejo/main` at that point. No push, no PR and no merge
is done by the execution session — the slice list below is the plan the human
carries out. Every cut below was proven in a throwaway worktree under `mktemp -d`
against the base each slice will actually land on (slice 1 against `forgejo/main`,
slices 2-5 against the parent tip `7bcfc394`), with `git cherry-pick -x` (and
`git apply` for the three homes of `6a57bbd8`), then `scripts/validate-changed.sh`,
`shellcheck`, and the repo's own checks per slice. The cumulative cut reproduced
the feature tip byte-for-byte (14 commits, 0 file differences outside this plan).

**Eight commits carry only this plan document** (`c28bb19d`, `b1f933cb`,
`965b9876`, `37450550`, `b1d45854`, `65496a32`, `46c6b4d8`, `162aea6a`), and
the ninth (`5a3cc246`) is this fix round. All of them are document-only and land
in slice 1 as the plan's **final state, squashed**; slices 2-5 carry behavior
only, and no slice leaves `Status: pending` task lines on `main`. The false claim
that "the boundaries are commit ranges" is deleted: slices 2 and 4 are
non-contiguous, and every cut is a cherry-pick, never a branch pointer.

`6a57bbd8` has three homes and is split with `git cherry-pick -n` + `git reset -p`
(or `git show <sha> -- <path>` per slice), never rewritten on the branch:

- `scripts/host-mint.sh` hunk → slice 2
- `scripts/host-seed.sh` header hunk → slice 3
- 50 lines of `tests/scripts/test-host-credential-provisioning.sh` → slice 5

Five slices, not the four sketched when the question was asked: keeping plan +
ADR + the mint wrapper together put ~800 lines in the first PR, which is the
oversized review the chain exists to avoid. Measured sizes are additions +
deletions against the parent base `7bcfc394`:

| Slice | Content | Commits (cherry-pick order) | ~lines | Cut verdict |
|---|---|---|---|---|
| 1 `decision` | this plan (final state, squashed), ADR-111, atomic INDEX row | `72748ecb` + doc final state | 184 | OK — `check-adr.sh` 7/7, `check-odd-plan.sh` (this file) PASS, `check-vocabulary.sh` clean, `validate-changed.sh` N/A (no manifests) |
| 2 `mint` | `scripts/host-mint.sh`, `scripts/host-mint.manifest`, mise `host:mint`/`host:revoke` (incl. both fixes) | `f1ccd0eb`, `e44f85bf`, split of `6a57bbd8` (host-mint hunk) | 570 | OK — `shellcheck` clean, `validate-changed.sh` N/A |
| 3 `seed` | `scripts/host-seed.sh`, mise `host:seed` | `47af8ca3`, split of `6a57bbd8` (host-seed hunk) | 360 | OK **in order (2→3)**: an isolated cherry-pick of `47af8ca3` conflicts in `mise.toml` because slice 2 already added `host:mint`/`host:revoke` there; cutting slice 3 after slice 2 resolves it automatically. `shellcheck` clean |
| 4 `docs` | lifecycle rewrite, gt-check-scopes remedy, operations guide, standard §6, matrix, `AGENTS.md`, ceremony skill + assets, three TILs + index | `b79941b2`, `087dacfb`, `2ad004f6`, `54a9c0b9`, `eeab1ad7` | 590 | OK — `shellcheck` (gt-check-scopes) clean, `check-vocabulary.sh` clean, `validate-changed.sh` N/A |
| 5 `proofs` | offline proof suite (88 assertions) | `e3a5d85b`, split of `6a57bbd8` (test hunk) | 425 | OK — `shellcheck` clean. The suite is **not** self-contained in this slice (it needs `host-mint.sh` from slice 2 and `host-seed.sh` from slice 3); it is proven in the cumulative cut, where it reports `88 passed, 0 failed` |

Slices 4 and 5 are the only ones that can be reordered: the docs describe
commands that slices 2 and 3 introduce (so they follow them), and the suite
tests both wrappers (so it follows them too). Everything else is strictly
ordered. Slice 3 depends on slice 2 through `mise.toml`; slice 5 depends on
slices 2 and 3 through the scripts it exercises.

## Objective

Close the last manual gap in the host credential plane: an agent must be able to **provision** the credentials it consumes — seed the OpenBao host record and mint/revoke a scoped Forgejo token — under the same single authorized unlock that already lets it read them. The human keeps exactly one act: authorizing the vault for the operation. Everything downstream is plumbing.

## Problem

`fix/keepassxc-bao-secrets-cli` made every agent CLI read its token from OpenBao, so no agent flow opens a second KeePassXC prompt. It stopped one step short: the record has to be **filled by the human**, with a `bao kv put` and a UI-minted PAT, before the agent can use any of it.

That is not a technical limit. Three findings, measured in this session (evidence below):

1. **Seeding is pure plumbing.** `bao kv put` is available to whoever holds `BAO_TOKEN` — which is the agent, right after the one authorized pop-up. The bar is prose (`host-credential-standard.md` §6 "written once by the human"; `human-vs-agentic-responsibility-matrix.md` "Humans do ceremonies"), not a capability gap.
2. **Forgejo can be minted by a token.** `docs/conventions/forgejo-token-lifecycle.md` states "with a token alone, the agent **cannot** mint" and offers only (a) the user's password or (b) `kubectl exec`. **Forgejo 17.0.1 — the version this cluster runs — exposes `POST|GET|DELETE /api/v1/admin/users/{username}/tokens`, admin-token-authenticated, "does not require Basic auth"** (`routers/api/v1/admin/user_token.go` + its route registration in `routers/api/v1/api.go`, both verified at tag `v17.0.1`). No password, no UI, no cluster write — and the DELETE closes the mint-use-DELETE lifecycle that today needs a second human act.
3. **The inconsistency.** The shipped agent path already hands the agent `forgejo_admin`'s PAT on demand, and that account is a site admin. Refusing the agent the *derivation* call while handing it the whole admin token is ceremony, not safety: the current state has the same power, no audit trail, and a pop-up per command.

The one genuinely impossible act is a **GitHub classic PAT** (C1/C1a/C3): UI + 2FA by provider design, and the Notifications API rejects App installation tokens. The agentic substitute there is the App broker that already exists (`gh-harness.sh --credential broker`, C2 only). That stays human and this feature does not change it.

## Specs (verbatim, user)

- **S1** "NO deberian ser los agents capaces de sembrar el registro ellos una vez dados los requirements? analiza deeply eso. Porque tengo que hacer 'bao' commands manuales yo y UI PAT creation u otras UI clicking operations innecesariamente?"
- **S2** "cuantos pop-ups requeriría un ack explicito por cada minteo? si va a ser muy seguido y +20 por dia, no. Pero si la PAT creation NO es tan concurrente y casual, y añade seguridad y control, implementemos ese diseño!"
- **S3** "Esto REQUIERE ADR + otras docs/ .md documentation files."
- **S4** "tambien un docs/til? o no hay docs/til content aca? documentation!"
- **S5** "una vez eso 'done', crea el nuevo worktree con ese ODD como primer commit"
- **S6** "ok, crea un odd/tasks/.md para este 'fix round', asi lo ejecuto en sesion fresca. Te parece lo correcto ? con todas las oepraciones necesarias para terminar la implementacion de este worktree."
- **S7** (accepted review finding, blocking) The declared delivery slices must be cuttable and proven: every commit assigned to a slice, every cut made by cherry-pick (not by branch pointer), every cut dry-run against the base that slice will actually land on — while this branch is stacked that is the **parent tip `7bcfc394`**, never `forgejo/main`, which does not yet contain `docs/conventions/host-credential-standard.md` or the `gt` harness that slices 4 edits — and re-proven against the then-current `forgejo/main` at cut time, with the per-slice result recorded in this document. "El plan de entrega no se puede cortar como está escrito."
- **S8** (accepted review finding) A structural refusal (scope `all`, the `read:admin|write:admin` group, a wildcard, an absent manifest, an account with no ceiling) must fire **before** the `BAO_TOKEN` gate, as `scripts/host-seed.sh` already validates its arguments before its gate. An impossible request must never cost a human pop-up.
- **S9** (accepted review finding) `host:mint -- status` must name a ceiling that has no measurement (today `renovate-bot` silently vanishes from the drift table), and the header's line/commit counts must be measured after the last commit of the round, never before it.

## Decision

Adopt the **ack-per-mint** design (S2), because minting is rare by construction (§Frequency), and make provisioning agentic (S1) behind four controls: a machine-enforced scope ceiling, an interactive ack, the `BAO_TOKEN` gate, and an audit line with a mandatory DELETE. Documentation is a first-class deliverable (S3, S4): one ADR, the standard, the lifecycle doc, the responsibility matrix, the ceremony skill, and three TILs.

## Design decisions to record (the rationalization, D1-D8)

- **D1 — The authorization boundary.** One authorized vault unlock (`eval "$(mise run bao:auth)"`, the only KeePassXC prompt) authorizes: reading any host credential, seeding a host-plane record, and minting a scoped Forgejo token. Minting additionally requires an explicit interactive ack (D2). **Unattended means no mint**: no ack, no credential creation.
- **D2 — What an "ack" is, honestly.** A human decision recorded in the session, not a cryptographic control: the agent prints the exact request (target account, scopes, purpose, delete plan), the human says yes, and the request + confirmation land in this plan's Log. Zero pop-ups. The *technical* controls are the manifest ceiling (D3), the vault gate (D1) and the audit line (D7) — an ack alone would be theater and must never be described as enforcement.
- **D3 — Scope ceiling in a manifest, not in prose.** `scripts/host-mint.manifest` declares, per target account, the maximum scopes an agent may mint (deny-by-default; anything outside is refused at parse time). It becomes the single scope source that `scripts/gt-check-scopes.manifest` reads too, so the two cannot drift.
- **D4 — Standing token per consumer, not per-session ephemerals.** Default: one stored credential per consumer (today `forgejo_admin_token`, `forgejo_registry_token`), rotated on a 90-day human-triggered cycle. Per-session ephemeral tokens are **not** adopted: they would need 20-100 mints/day (§Frequency) and the lifecycle doc's own sunset measurement says scope needs are front-loaded, ~zero later.
- **D5 — Create is plumbing; overwrite is rotation.** `host:seed` writes a record only when absent. Overwriting an existing property is a rotation and requires `--rotate` plus the D2 ack, mirroring the converge rotate guard (`bao-converge:30-36,178-189`, ADR-088 §9). A blind overwrite invalidates whatever consumer already holds that value — the 2026-10 incident that produced the guard.
- **D6 — The host plane stays outside the ESO payload contract.** `secrets/contract.yaml` describes `k8s/*` payloads External Secrets projects (`external-secrets-contract.md` §12), and host-plane records are never ESO-projected. The new lane inherits the contract's generator and rotation *vocabulary* without adding a contract payload.
- **D7 — Mint-use-DELETE becomes machine-enforced.** Every mint records the token id and the audit line; `host:revoke` deletes by id. The lifecycle's own rule — "a token without a recorded delete is an incident" — becomes checkable instead of aspirational.
- **D8 — Provider-UI-only credentials stay human.** GitHub classic PATs (C1/C1a/C3) cannot be minted by any API; the agentic substitute is the App broker (C2), already shipped. The matrix keeps those rows human and says why, so nobody "fixes" them later by storing the account password.

## Frequency (why an ack per mint is affordable — S2)

| Mode | Mint events | Ack cost |
|---|---|---|
| Standing token per consumer (D4, adopted) | seeding 2 + rotation 2/quarter + ~2 new consumers/year ≈ **12/year, ~1/month** | ~1 human interaction/month — adopt |
| Per-session ephemeral tokens (rejected) | every agent session, several per session ≈ **20-100/day** | unaffordable — reject |

Consumers today: `gt` (agent CLI), `podman` (registry PAT), `renovate-bot` (own account, own lifecycle). The lifecycle doc's sunset clause measures "10 consecutive agent sessions needing no new scope" — the repo's own data says new scopes are rare, so the second row is not the future this repo is heading for.

## Tasks

- T0 — this ODD document + Engram mirror + first commit (S5) · Route: inline · Status: done · Commit: c28bb19d
- T1 — ADR-111 "Host credential provisioning under one authorized unlock" + atomic `docs/adr/INDEX.md` row; D1-D8 recorded there (S3) · Route: inline · Status: done · Commit: 72748ecb
- T2 — rewrite `docs/conventions/forgejo-token-lifecycle.md`: the admin token routes, retire path (b), state the ack and D4 (S1, S2) · Route: inline · Status: done · Commit: b79941b2 (+087dacfb, the operations guide that still taught the retired path)
- T3 — `scripts/host-mint.sh` + `scripts/host-mint.manifest` + `mise run host:mint` / `host:revoke` (S1, S2) · Route: inline · Status: done · Commit: f1ccd0eb
- T4 — `mise run host:seed` (create-vs-rotate, D5) (S1, S2) · Route: inline · Status: done · Commit: 47af8ca3
- T5 — `docs/conventions/host-credential-standard.md` §6 + provisioning section; `AGENTS.md` bullet; `docs/guides/human-vs-agentic-responsibility-matrix.md` rows (S1, S3) · Route: inline · Status: done · Commit: 2ad004f6
- T6 — `.agents/skills/forgejo-token-ceremony/SKILL.md` reduced to one human step (S1, S3) · Route: inline · Status: done · Commit: 54a9c0b9
- T7 — three TILs + `docs/til/README.md` index rows (S4) · Route: delegated (one bounded writer, background; its own commit stayed with the parent) · Status: done · Commit: eeab1ad7
- T8 — verification: shellcheck, mock Forgejo API + mock OpenBao proofs, every refusal path, `check-adr.sh`, `check-odd-plan.sh`, `check-vocabulary.sh`, `check-base-integrity.sh --all` (S1-S4) · Route: inline · Status: done · Commit: e3a5d85b (suite) + e44f85bf (the defect it found) + the close-out doc commit
- T9 — repair the delivery table and **prove** every slice by dry-run against the parent tip `7bcfc394` (slice 1 against `forgejo/main`); assign the eight plan-only commits into slice 1 (squashed final state); split `6a57bbd8` across its three real homes (S6, S7) · Route: inline · Status: done · Commit: c7c01aaa
- T10 — move the structural refusals ahead of the vault gate in `scripts/host-mint.sh` (preflight order: manifest → scope syntax → ceiling → BAO_TOKEN → ack), match `host-seed.sh`, update the lifecycle's documented order + the script header, widen the suite with BAO_TOKEN-unset assertions (101 assertions, 0 failed) (S8) · Route: inline · Status: done · Commit: 3deb158b
- T11 — `host:mint -- status` now names ceilings without a dated measurement (`renovate-bot` → `drift unknown — no dated measurement in gt-check-scopes.manifest`), rc=1 stays reserved for holds ⊄ ceiling; suite assertion M19 added (102 assertions, 0 failed) (S9) · Route: inline · Status: done · Commit: a49040ff
- T12 — close-out: full gate set green (check-adr 7/7, check-odd-plan PASS, check-vocabulary 0 NEW, check-base-integrity PASS, shellcheck rc=0, suite 102/0); header counts recomputed (26 commits, 2,496 authored lines); honest delivery attribution recorded; human-gated items left pending; parent-first closure steps written (S6) · Route: inline · Status: done · Commit: f4ce9f6f
- T13 — live-found transport fix (2026-11-06): reads via `bao read` (direct GET, no mounts preflight), writes with the mount-relative key; stub aliases `read`; suite still 102/0; live probes (read/put/patch/metadata) recorded in L20 · Route: inline · Status: done · Commit: f19fdf7f (S6)
- T14 — live-found response-shape + bootstrap-scope fix (2026-11-06): parser reads `.sha1` (wire name, Go field Token json:"sha1") with `.token` fallback, stub emits the real shape; 403 names the missing `write:admin`; default URL `:443`; argv never echoed; Usage documents redirect-first (mise drops stdin); bootstrap = ceiling-six + human-issued `write:admin` recorded in lifecycle/standard/ADR-D3; suite 102/0; live mint pending re-run · Route: inline · Status: done · Commit: 060135f1 (S1, S6)

### T3 detail

Mirror the shape of `scripts/gt-harness.sh` (header SSOT comment, `set -euo pipefail`, `die` with names-only messages, subcommands). Subcommands: `request` (prints the exact mint request: account, scopes, purpose, delete plan — no side effects), `mint --ack <nonce>`, `revoke <id>`, `status`. Preflights, each refusing with exit 2 and a names-only message: no `BAO_TOKEN`; target account absent from the manifest; any requested scope outside the account's ceiling; `--ack` missing or not matching the nonce `request` printed; the admin credential absent from OpenBao. The minted value goes to stdout **once** for the caller to capture, never to a log; the audit line carries the account, scopes, purpose, token id and a fingerprint, never the value.

### T4 detail

`mise run host:seed --path <record> --property <name>`: reads the record first; absent record or absent property → write (plumbing, D5); present property → refuse unless `--rotate` and the D2 ack. Values arrive on stdin (never argv, never echoed), and the script prints only the path, the property names written and whether it created or rotated.

### T9 detail

The delivery table is a plan, and a plan that was never proven is a guess. Repair it in this order:

1. **Assign every commit.** The eight plan-only commits (`c28bb19d`, `b1f933cb`, `965b9876`, `37450550`, `b1d45854`, `65496a32`, `46c6b4d8`, `162aea6a`) all edit this document, which is a document and not a behavior: land its **final state** in slice 1, squashed. Then slices 2-5 carry behavior only, and no slice leaves `Status: pending` task lines on `main`.
2. **Say cherry-pick, not range.** Slices 2 and 4 are non-contiguous (`f1ccd0eb` is commit 5 while its fixes `e44f85bf`/`6a57bbd8` are 13 and 15; `b79941b2` is 4 while the rest of slice 4 spans 7-10). Every cut is `git cherry-pick -x` onto a branch taken at `forgejo/main` (after the parent merges). Delete the false sentence; do not soften it.
3. **Split `6a57bbd8`.** It carries three homes: the `scripts/host-mint.sh` hunk (slice 2), the `scripts/host-seed.sh` header hunk (slice 3), and 50 lines of `tests/scripts/test-host-credential-provisioning.sh` (slice 5, whose file does not exist before `e3a5d85b`). Use `git cherry-pick -n <sha>` then `git reset -p`, or `git show <sha> -- <path>` per slice. This split rewrites the slice, never the branch.
4. **Prove each cut** in a throwaway worktree under `mktemp -d`, per `AGENTS.md` ("Prove a slice before you cut it"): cherry-pick the slice in order, then run `scripts/validate-changed.sh` (the repo's L2/L3 gate), `shellcheck` on what the slice touches, and `bash tests/scripts/test-host-credential-provisioning.sh` in every slice that contains the suite. **Base correction:** dry-run against the **parent tip `7bcfc394`**, not `forgejo/main`. This branch is stacked, and slice 4 edits `docs/conventions/host-credential-standard.md` (created by the parent, absent from `forgejo/main`), so a dry-run on `forgejo/main` would fail for a reason that is not a slice defect. Slice 1 is the only one that can be proven on `forgejo/main` today; re-prove all of them against the then-current `forgejo/main` at cut time, after the parent merges. Remove the worktree afterwards (`git read-tree --reset -u HEAD` if the index blocks removal; never `--force`).
5. **Record per slice**: commits, cut verdict, which checks ran, and the failing line if any. A slice that cannot be cut is a finding, never a silent reorder. If one genuinely cannot be cut, propose the smaller chain and say why.
6. Recompute the header counts **after** this round's last commit, naming the base (`7bcfc394`). Stop quoting "17 commits".
7. Update this document and the Engram mirror (`odd/host-credential-provisioning/tasks`).

### T10 detail

`scripts/host-mint.sh:296-310` runs `preflight()` as: `BAO_TOKEN` → manifest present → scope syntax → ceiling → ack. Probes on 2026-11-05 showed the gate masking every structural refusal (`--scope write:admin`, `--scope all`, an account with no ceiling, `HOST_MINT_MANIFEST=/nope` all answered "BAO_TOKEN is unset"). `scripts/host-seed.sh:parse_args` already validates path and properties before its gate, so the two sibling wrappers disagree.

Apply this order: (1) manifest present, (2) scope syntax, (3) account and scope ceiling, (4) `BAO_TOKEN`, (5) the ack nonce. Steps 1-3 are argument validation over a public file and leak nothing; 4-5 are authorization. The gate must still precede any network call and any vault read. Then update the documented order at `docs/conventions/forgejo-token-lifecycle.md:115` ("What is enforced, in order…") in the same commit, and widen the suite so each structural refusal asserts exit 2 plus its message **with `BAO_TOKEN` unset**.

This is a design decision and the human owns it. If the human prefers gate-first, record that in the Log instead and change nothing in the code — but then the two wrappers must be made consistent in the other direction, and the doc must say why an impossible request is allowed to cost a pop-up.

### T11 detail

`cmd_status` (`scripts/host-mint.sh:400-425`) iterates the **measured** manifest only, so a ceiling without a measurement is invisible: `renovate-bot` has a line in `scripts/host-mint.manifest` and none in `scripts/gt-check-scopes.manifest`, and today it appears nowhere in the drift table. Add a non-fatal row per ceiling account with no measurement (`drift unknown — no dated measurement in gt-check-scopes.manifest`), keep `rc=1` reserved for *holds ⊄ ceiling*, and add one assertion to the suite. Then recompute the header counts (S9).

### T12 detail

- Re-run the whole gate set: `check-adr.sh`, `check-odd-plan.sh`, `check-vocabulary.sh`, `check-base-integrity.sh --base forgejo/main --all`, `shellcheck`, and the proof suite. Record each verdict in the Log with its output summary.
- Keep the live confirmation **human-gated and pending**: one real acked mint, one `host:revoke`, one seeded property. Never simulate it, never mark it done.
- Record the delivery attribution honestly: the plan says "human-chosen 2026-11-05" for `feature-branch-chain`, and a review could not verify that decision from outside the execution session. Either the human confirms it in the Log or the line is corrected to "proposed by the execution session, pending human choice".
- Write the parent-first closure steps for the human: merge `fix/keepassxc-bao-secrets-cli` → `git rebase --onto forgejo/main fix/keepassxc-bao-secrets-cli feat/host-credential-provisioning` → cut the proven slices → push → PRs from a fresh review session.
- No push, no PR, no merge, no `wt` from the execution session.

### T13 detail

Live finding from the 2026-11-06 confirmation session (L20): with CLI `bao v2.7.1`
against server 2.6.2, `bao kv get` preflights `sys/internal/ui/mounts` even with
`-mount=` and even as root (403) — so `read_record` (`host-seed.sh`) and
`read_admin_token` (`host-mint.sh`) could never read in vivo, and the wrappers
failed before their own classification ran. `bao read` is a direct GET on the
full API path (absent → `No value found at <path>`, rc=2 — the string the
classifiers already match), and `kv put/patch/metadata` with `-mount` + a
mount-relative key succeed. Fix, in this commit: both reads via `bao read`;
writes via `rel_key` stripped from the asserted `<mount>/data/` prefix (plus a
new refusal for paths outside the active mount); the stale `-mount` comment
corrected; the suite stub aliases `read` to `get`. CAS semantics unchanged
(create `-cas=0`, rotate `-cas=<version>`). Verified: `shellcheck` clean,
suite 102/0, and the human's live probes (read-ok, put-ok, patch-ok,
metadata-ok, scratch probe created + deleted via API).

### T14 detail

Live findings from the 2026-11-06 session, second half (L21): (a) the admin
token routes require the Admin scope category at Write level for POST/DELETE
(`tokenRequiresScopes(Admin)`, `requiredScopeLevel`, `reqSiteAdmin` in
`routers/api/v1/api.go` v17.0.1) — a site-admin account alone answers 403, so
the stored bootstrap credential must carry `write:admin` (human-issued once;
never minteable; the minting key stays strictly more powerful than anything it
can create — lifecycle doc, standard §6, ADR-111 D3); (b) the mint response
carries the value as `sha1`, not `token` (Go field `Token`, `json:"sha1"` —
`modules/structs/user_app.go` v17.0.1; two live mints returned id with no
`.token`, reproducible), so the parser now reads `.sha1 // .token` and the
suite stub emits the real shape; (c) `:9443` is dead post-incident, `:443`
serves — default URL changed, override kept; (d) usage errors no longer echo
argv (a live token walked through stderr and history); (e) values go via file
redirect, not pipe, because `mise run` does not forward stdin (observed, not
yet root-caused). Fix in this commit. Verified: `shellcheck` clean, suite
102/0 against the `sha1` shape. Live re-run of the mint (orphans 45, 46
revoked with recorded DELETEs) pending at commit time.

## Acceptance criteria

- An agent can go from "empty host plane" to a working `mise run gt:agent` with one authorized unlock plus one ack per minted credential — no `bao kv put` typed by the human, no PAT created in the UI.
- `host:mint` cannot exceed the manifest ceiling, cannot run unattended, and leaves an audit line with a token id that `host:revoke` can delete.
- `host:seed` creates absent records and refuses to overwrite without `--rotate` + ack.
- The lifecycle doc no longer claims the agent cannot mint, and path (b) (`kubectl exec`) is retired.
- ADR-111 exists, passes `scripts/check-adr.sh`, and carries D1-D8; the INDEX row lands in the same commit.
- Three TILs exist with their `docs/til/README.md` rows; the standard, AGENTS.md, the matrix and the ceremony skill all point at the ADR instead of restating it.
- GitHub classic PAT rows stay human, with the provider reason written down.

## Constraints

- Signed commits (`git commit -S -s`), no AI `Co-Authored-By` trailers; `forgejo` is canonical; no push and no PR from the execution session (the human decides, and the closure review runs in a fresh session).
- Never print, log, persist or paste a token value; the minted value reaches exactly one process.
- The live instance and the live vault are **not** test targets in this session (the `:443` front door is down in the ongoing gateway incident, and the ack model needs the human present). Proof runs against mocks; live confirmation is a human-gated close-out item, never faked.
- `secrets/contract.yaml` is untouched (D6) — the host plane is not an ESO payload.
- Stay in this worktree; the parent branch is the base and is not modified from here.
- `scripts/check-base-integrity.sh --base forgejo/main --all` before any push; `scripts/check-adr.sh` when `docs/adr/` changes.

## Evidence (gathered 2026-11-05, read-only)

- `docs/conventions/forgejo-token-lifecycle.md:72-88` — "with a token alone, the agent cannot mint" (the claim T2 corrects); `:90-112` path (b) and its bounds; `:114-130` pre-approved matrix; `:132-136` sunset clause.
- Forgejo `v17.0.1`: `routers/api/v1/admin/user_token.go` (`POST /admin/users/{username}/tokens`, "admin-only and does not require Basic auth"; `DELETE /{id}`) and `routers/api/v1/api.go` route registration — fetched from `codeberg.org/forgejo/forgejo` at that tag.
- `docs/guides/github-credentials-runbook.md:216-224` — "GitHub cannot rotate a PAT for you"; `scripts/gh-harness.sh:283-380` — the C2 broker.
- `mise/tasks/cluster/bao-converge:30-36,178-189,337-345` — additive converge, rotate guard, `bao kv put` write; `docs/conventions/external-secrets-contract.md:58-76,139-150,300-318` — path shape, generator vocabulary, rotation classes.
- `docs/guides/human-vs-agentic-responsibility-matrix.md:8-11,18-27` — "Humans do ceremonies… Agents do plumbing" and the per-class rows.
- `.agents/skills/forgejo-token-ceremony/SKILL.md:26-38` — the 7 steps, two of them human.
- `scripts/gt-check-scopes.sh:8,95-99` — diagnose-only, remedy labelled "acto humano".
- `AGENTS.md:53` — live cluster is post-merge single-writer only (why path (b) could not run pre-merge anyway).
- `docs/conventions/host-credential-standard.md:119-133` — the §6 "human seeds" text this feature rewrites.

## TDD

OFF. No unit runner exists for shell or docs in this repo, and the repo's verification doctrine for scripts is proof by effect. Per task: `shellcheck` on every touched script, refusal-path proofs (each exit code + message), and mock-API/mock-vault happy paths. At closure: the full gate set named in T8. The execution session must not invent a test harness, and must not touch the live instance or vault to "verify".

## Human-gated close-out (not agent work)

These are the human's acts, in order. None of them may be performed or simulated by an execution session.

1. Bring the `:443` front door back (ongoing gateway incident) and start the OpenBao port-forward.
2. Authorize the vault once (`eval "$(mise run bao:auth)"`) and run the live confirmation: one acked mint on `forgejo_admin`, one `mise run host:revoke` with the id from the audit line, one seeded property. Record the three outcomes in the Log.
3. Seed `secret/data/host/agent/gt` (`forgejo_admin_token`, `forgejo_registry_token`) if it is still absent — the parent branch's `gt:agent` and `podman:login` refuse until it exists, by design.
4. Merge the parent `fix/keepassxc-bao-secrets-cli`, then rebase this branch onto `forgejo/main` (parent-first, `--onto`).
5. Cut the slices exactly as T9 proved them, push, open the PRs, and arm auto-merge per PR.

## Log

- L1 (verbatim, user, 2026-11-05): "espera, esto puede ser OTRA adicion al harness.
  NO deberian ser los agents capaces de sembrar el registro ellos una vez dados los requirements? analiza deeply eso.
  Porque tengo que hacer 'bao' commands manuales yo y UI PAT creation u otras UI clicking operations innecesariamente?"
- L2 (verbatim, user, 2026-11-05): "cuantos pop-ups requeriría un ack explicito por cada minteo? si va a ser muy seguido y +20 por dia, no.
  Pero si la PAT creation NO es tan concurrente y casual, y añade seguridad y control, implementemos ese diseño!
  2: el nuevo endpoint admin es espectacular! buena noticia.
  algo mas que tengamos que racionalizar en terminos de diseño y estandares del workflow? o no?
  Esto REQUIERE ADR + otras docs/ .md documentation files.
  tambien un docs/til? o no hay docs/til content aca?
  documentation!
  una vez eso 'done', crea el nuevo worktree con ese ODD como primer commit"
- L3 (parent session, 2026-11-05): deep analysis delivered in chat before this plan existed: the three-act classification (seeding = doctrinal, Forgejo mint = doctrinal + the lifecycle doc is factually outdated, GitHub classic PAT = technically impossible), the Forgejo v17.0.1 admin token routes verified at the tag, and the consistency argument (the agent already holds a site-admin PAT on demand). User answered the frequency question by setting the criterion: frequent → no ack, rare → ack. Frequency measured at ~1 mint/month under the standing-token design (§Frequency), so the ack design is adopted.
- L4 (this session, 2026-11-05): T0. Worktree created with `wt switch --create feat/host-credential-provisioning --base=@` from `fix/keepassxc-bao-secrets-cli` (`7bcfc394`) — stacked on purpose: `host-credential-standard.md`, `scripts/gt-harness.sh` and `mise run gt:agent` exist only on the parent, and T2/T5/T6 edit them. Parent-first closure applies: merge the parent, then `git rebase --onto forgejo/main <parent> feat/host-credential-provisioning`, then merge this one. This document is the branch's first commit, as S5 asks.
- L5 (rationalization recorded, 2026-11-05): the answer to "algo mas que tengamos que racionalizar" is D1-D8. The three that were previously implicit and would have rotted: **D2** (an ack is a human decision, not a control — the controls are the manifest, the vault gate and the audit line), **D4** (standing token per consumer, not per-session ephemerals, with the measurement that decides it), **D5** (create is plumbing, overwrite is rotation — the 2026-10 incident rule now applies to the host plane, which never inherited it). Also noted for a follow-up outside this feature: `mise run bao:audit --live` builds `-mount=X <mount-relative path>`, which OpenBao 2.7.1 resolves verbatim, so it would report every record as `live-missing-record` (recorded in the parent plan's L7; not fixed here).
- L6 (verbatim, user, 2026-11-05): "Sesión fresca. CWD: /home/aner/workspaces/homelab.feat-host-credential-provisioning

   Ejecutá de punta a punta odd/tasks/host-credential-provisioning.md — T1 a T8.
   T0 ya está hecho (c28bb19d, primer commit del branch). Leé el documento completo
   antes de escribir, y appendé este prompt verbatim como próxima entrada del Log.

   ANTES DE ESCRIBIR (reconciliación, no negociable):
   - mem_context, después mem_search scopeado a este feature, y leé el archivo real.
   - git log --oneline -5 ; scripts/check-base-integrity.sh --base forgejo/main --all
   - Confirmá que estás en feat/host-credential-provisioning. El branch está STACKEADO
     sobre fix/keepassxc-bao-secrets-cli (7bcfc394): el padre NO se modifica desde acá.
     El cierre es parent-first (merge del padre, rebase --onto forgejo/main, después este).

   LÍMITES (los specs S1-S5 están en el doc; esto es lo que no se negocia):
   - TDD OFF (el doc lo declara). No inventes harness de tests. Prueba por efecto:
     mock de la API admin de Forgejo + mock de OpenBao, y cada refusal path con su
     exit code y su mensaje.
   - El vault vivo y la instancia viva NO son target de test: el front door :443 está
     caído y el modelo de ack necesita al humano presente. Cualquier confirmación viva
     se reporta como pendiente human-gated; jamás se simula.
   - Nunca imprimas, loguees ni persistas un valor de token; el valor minteado llega a
     un solo proceso. Nunca `gh auth token` ni `gt auth token`. Nunca `secrets/contract.yaml`.
   - Un commit firmado por tarea (git commit -S -s, Conventional Commits), con su sha
     registrado en el doc + mirror Engram (topic odd/host-credential-provisioning/tasks).
     Sin push, sin PR, sin merge, sin `wt`.
   - ADR-111 + fila atómica en docs/adr/INDEX.md. El skill adr-author NO está instalado
     acá: caé a ADR-053 (lifecycle) + ADR-055 (governance) + INDEX atómico, y pasá
     scripts/check-adr.sh.
   - Routing: inline por tarea (cada una ≤2 áreas, una unidad de comportamiento). Si
     encontrás una tarea que es realmente multi-archivo no trivial, re-ruteala a UN
     writer acotado y registralo en el doc — ejecutar inline pasando un trigger es defecto.
   - D2 es la trampa del diseño: el ack es una DECISIÓN registrada, no un control. Si el
     código o la doc lo presentan como enforcement, está mal. Los controles son el techo
     del manifest, el gate de BAO_TOKEN y la línea de auditoría con DELETE.

   AL CERRAR:
   - Corré check-adr.sh, check-odd-plan.sh, check-vocabulary.sh, shellcheck de todo lo
     tocado, check-base-integrity.sh --all.
   - Reportá: resultado verificado, cada check fallido/omitido/pendiente, la línea Risk:
     y el siguiente paso. Si el forecast (~850 líneas) se confirma, preguntame la
     estrategia de cadena (delivery es ask-on-risk) — no la asumas."
- L7 (T1, 72748ecb): ADR-111 written with D1-D8 and an atomic INDEX row in the same commit (ADR-055 rule 5). Route inline: one record + one cache row, no trigger. `scripts/check-adr.sh` at the time: all 6 tree checks PASS; re-run with `--base forgejo/main` at T8: 7/7 PASS.
- L8 (T2, b79941b2 + 087dacfb): the lifecycle doc now states the measured route (admin token CRUD at tag `v17.0.1`, admin-token auth, no Basic auth), keeps the human-password path as the exception, retires the in-pod `kubectl exec` mint with its replacement named, and replaces the sunset clause that guarded the retired path. Two collateral fixes, both in the same rule: the duplicated `gt-check-scopes.manifest` paragraph was dropped, and `scripts/gt-check-scopes.sh` now prints the `host:mint` remedy instead of the blessed `kubectl exec` one — a script whose stderr teaches doctrine is doctrine. `087dacfb` came from grepping the repo for the retired command at T8 and finding `docs/guides/ci/forgejo-token-operations.md` still teaching it as path (b).
- L9 (T3, f1ccd0eb): `scripts/host-mint.sh` (request/mint/revoke/status) + `scripts/host-mint.manifest` (per-account ceiling, deny by default) + `mise run host:mint` / `host:revoke`. **D3 refinement, recorded in ADR-111 D3 and the manifest header:** the plan said the ceiling file "becomes the single scope source that `gt-check-scopes.manifest` reads too". Those two files answer different questions — what an account *holds* (measured, dated) versus what it *may be given* (a bound) — and merging them would make the scope gate assert on a bound instead of on evidence. Implemented instead: the ceiling is the mint authority, the measured file stays the measurement, and `host-mint.sh status` asserts granted ⊆ ceiling, exiting 1 on drift. The mechanism is better than the plan's; no user spec (S1-S5) changed.
- L10 (T4, 47af8ca3): `scripts/host-seed.sh`. **Plan deviation, deliberate:** the plan wrote `host:seed --path <record> --property <name>` with a bare value on stdin. A host record holds several properties (`secret/data/host/agent/gh` has six), and a bare value gives no typo protection, so `--property` is repeatable and stdin carries `NAME=value` lines; a name outside the batch and a batch property with no line are both refusals. Each property still gets its own create-vs-rotate decision, and the batch is validated in full before the first write. CAS is what makes both directions safe: `bao kv put -cas=0` creates only if absent, `bao kv patch -cas=<version read>` rotates only if nobody else did.
- L11 (T5, 2ad004f6): standard §6, the matrix and `AGENTS.md` in one commit. Route justification for a three-file task staying inline: it is ONE unit of behavior (the same rule stated where each reader looks), and the writer trigger fires on 2+ *independent* units of behavior, never on file count alone (`git show --stat`: 56/11).
- L12 (T6, 54a9c0b9): the ceremony skill is now (a) reuse, (b) agent mint with request/ack/mint, (c) human password run out of ceiling, with the ceiling named as the control and the ack graded as a record. Two asset defects fixed in passing: `assets/mint-request.md` demanded an "Expiry" the API cannot honour (Forgejo has no token TTL, as the lifecycle doc says), and `references/rationale.md` still argued the pre-ADR-111 rule without the manifest bound.
- L13 (T7, eeab1ad7): three TILs delegated to ONE bounded writer in the background (`gentle-ai-worker`, task `mw3o7zya-1-fnb7`) — the unit needed several reads and writes across four files and the session had reached the context backstop. The writer returned 35/39/35 lines, `check-vocabulary.sh` clean, and touched only `docs/til`; the parent verified the files and made the commit (a writer never commits).
- L14 (T8, e3a5d85b + this close-out commit): `tests/scripts/test-host-credential-provisioning.sh`, 79 assertions, 0 failed, fully offline (stub `bao`, stub `curl`, `FAKE-` markers only). **It is falsable and it earned that immediately:** against the pre-fix `host-mint.sh` it went red on 6 checks and exposed a real defect — `admin="$(read_admin_token)"` ran inside a command substitution, so a `die` there killed only the subshell and the mint proceeded with an EMPTY credential (visible only as a missing `Authorization` header). Fixed in `e44f85bf` by reading the admin token in `cmd_mint`/`cmd_revoke` and passing it in, which is what `scripts/gt-harness.sh` already did with `if ! token="$(...)"`. Gates at close: `check-adr.sh --base forgejo/main` 7/7 PASS · `check-odd-plan.sh` PASS · `check-vocabulary.sh` clean (0 NEW) · `check-base-integrity.sh --base forgejo/main --all` PASS (ancestry, tree-drift, 0 behind) · `shellcheck` clean on `host-mint.sh`, `host-seed.sh`, `gt-check-scopes.sh` and the suite.
- L15 (close-out, 2026-11-05): **open, human-gated:** the live confirmation — one real acked mint, one `host:revoke`, one seeded property — has NOT run. It is not attempted for two reasons the plan already fixed: the `:443` front door is down in the ongoing gateway incident, and an ack model needs the human present. Nothing about it was simulated; the offline suite proves the refusals and the plumbing, not the instance. Delivery: measured ~2,290 authored lines vs the ~850 forecast (~2.7x), so the chain strategy is asked, not assumed. Per-commit sizes against the parent base: host-mint 490 (f1ccd0eb) · host-seed 357 (47af8ca3) · proof suite 421 (e3a5d85b) · ADR-111+INDEX 184 (72748ecb) · lifecycle+scopes 185 (b79941b2) · docs set 56 (2ad004f6) · skill+assets 155 (54a9c0b9) · TILs 112 (eeab1ad7) · small follow-ups the rest.
- L16 (T8, verification round, 6a57bbd8): an independent read-only verification pass (`gentle-ai-verify`) was run over `7bcfc394..HEAD` because the change names two Task Size high-risk items (item 2: a new write capability in the credential plane; item 6: no test covered the `gt-check-scopes.sh` message this feature rewrote). It reproduced the suite (79/0 at the time) and returned six verdicts; five HOLD with `path:line` evidence and one real defect: `assert_scope_syntax` refused `all` but the **admin group** was only stopped later by the ceiling, so the code comment promised more than the code did — a ceiling line edited to include `write:admin` would have minted site administration. Fixed in `6a57bbd8` (structural `read:admin|write:admin` refusal before the ceiling lookup), with the suite widened to 88 assertions covering that case (a test manifest that deliberately lists `write:admin`), the space/comma scope-smuggling form, and the mid-batch failure behaviour now stated in `host-seed.sh`'s header instead of being implicit. Two advisories were accepted as-is and are recorded in the verification handoff: the admin PAT travels as a curl header argument (visible to a local `ps` observer, standard for the CLI it drives), and `host:revoke` does not consult the ceiling (by design — D7 makes the safe direction the easy one, and revoking already requires the admin credential).
- L17 (verbatim, user, 2026-11-05): "ok, crea un odd/tasks/.md para este 'fix round', asi lo ejecuto en sesion fresca. Te parece lo correcto ? con todas las oepraciones necesarias para terminar la implementacion de este worktree." — **Shape decision:** no second document.
- L19 (close-out, 2026-11-05): T9-T12 executed. Verdicts: T9 done (slices proven, table repaired, 8 plan-only commits assigned to slice 1 as squashed final state, `6a57bbd8` split across slices 2/3/5). T10 done (structural refusals now precede the vault gate; suite widened to 101 assertions). T11 done (status names ceilings without measurements; M19 added; 102 assertions). T12 done (gate set green, counts recomputed, delivery attribution corrected to 'proposed by the execution session, pending human choice').
  Gate set results: check-adr.sh 7/7 PASS (109 ADR files, 108 INDEX rows); check-odd-plan.sh PASS (this file); check-vocabulary.sh 0 NEW forbidden-alias hits (142 unqualified-pipeline info-only); check-base-integrity.sh --base forgejo/main --all PASS (ancestry, tree-drift, 0 behind); shellcheck rc=0 on host-mint.sh, host-seed.sh, gt-check-scopes.sh, test-host-credential-provisioning.sh; proof suite 102 passed, 0 failed.
  Slice proof table (base: slice 1 on forgejo/main; slices 2-5 on parent tip 7bcfc394):
  | Slice | Commits (cherry-pick order) | Cut | Checks run |
  |---|---|---|---|
  | 1 decision | 72748ecb + doc final state | OK | check-adr 7/7, check-odd-plan (this file) PASS, check-vocabulary clean, validate-changed N/A |
  | 2 mint | f1ccd0eb, e44f85bf, split 6a57bbd8 (host-mint hunk) | OK | shellcheck clean, validate-changed N/A |
  | 3 seed | 47af8ca3, split 6a57bbd8 (host-seed hunk) | OK in order 2→3 (isolated cherry-pick conflicts in mise.toml) | shellcheck clean, validate-changed N/A |
  | 4 docs | b79941b2, 087dacfb, 2ad004f6, 54a9c0b9, eeab1ad7 | OK | shellcheck (gt-check-scopes) clean, check-vocabulary clean, validate-changed N/A |
  | 5 proofs | e3a5d85b, split 6a57bbd8 (test hunk) | OK | shellcheck clean; suite not self-contained (needs slices 2+3), proven in the cumulative cut: 102/0 |
  Cumulative cut: 14 cherry-picks on 7bcfc394 → tree byte-identical to the feature tip (0 file differences outside this plan).
  Pending (human-gated, never simulated): (1) bring the :443 front door back and start the OpenBao port-forward; (2) authorize the vault once and run the live confirmation (one acked mint on forgejo_admin, one host:revoke with the audit id, one seeded property) — record the three outcomes here; (3) seed secret/data/host/agent/gt if still absent; (4) merge the parent fix/keepassxc-bao-secrets-cli, then rebase this branch onto forgejo/main (--onto); (5) cut the proven slices, push, open PRs, arm auto-merge per PR from a fresh review session.
  Parent-first closure steps for the human: merge fix/keepassxc-bao-secrets-cli → git rebase --onto forgejo/main fix/keepassxc-bao-secrets-cli feat/host-credential-provisioning → re-prove all five slices against the then-current forgejo/main (slice 1 already proven there) → cut slice 1 (branch at forgejo/main tip), then slices 2-5 in order (each branch at the previous slice's tip) → push → open PRs → arm auto-merge. No push, no PR, no merge, no wt from this execution session.
  Risk: item 2 (new write capability in the credential plane) and item 6 (no test covered the gt-check-scopes.sh message this feature rewrote, now covered). Item 3 (shared code): the preflight reorder touches a path that cmd_request and cmd_mint both use; verified by the suite. No other unrequested behavior change detected in the diff.
- L18 (verbatim, user, 2026-11-05): "Sesión fresca. CWD: /home/aner/workspaces/homelab.feat-host-credential-provisioning

   Ejecutá odd/tasks/host-credential-provisioning.md, tareas T9 a T12, en ese orden.
   T1-T8 están done (20 commits). Leé el documento completo antes de escribir, y
   appendé este prompt verbatim como L18.

   CONTEXTO QUE NO PODÉS SALTEAR:
   - La sección "Delivery decision" del header está marcada DISPUTED: es una
     hipótesis, no un plan. T9 la repara. No cortes ninguna slice ni pushees nada.
   - L17 tiene el review completo con la evidencia (posiciones de commit, probes,
     path:line). Es la fuente de S7-S9; no la re-derives.
   - T9 paso 4: el dry-run va contra el tip del PADRE (7bcfc394), NO contra
     forgejo/main. Está explicado ahí; si te parece que no, pará y preguntá en vez
     de "arreglarlo".
   - T10 es una decisión de diseño: aplicá el orden recomendado (manifest →
     sintaxis → techo → gate → ack). Si encontrás un argumento real en contra,
     pará y preguntá; no improvises el orden inverso.

   LÍMITES:
   - TDD OFF. La verificación es por efecto: shellcheck, la suite existente, y los
     dry-runs de T9. No inventes harness nuevo.
   - El vault y la instancia vivos NO son target de test. La confirmación viva
     (mint con ack, revoke, seed) es human-gated: se registra pendiente, nunca se
     simula, nunca se marca done.
   - Dry-runs en worktree descartable bajo mktemp -d, removido al final
     (git read-tree --reset -u HEAD si el índice bloquea; nunca --force). El
     worktree que te dieron no se usa para cherry-picks.
   - Un commit firmado por tarea (git commit -S -s). Sin push, sin PR, sin merge,
     sin `wt`. Nunca imprimas ni persistas un valor de token.
   - Actualizá el doc + el mirror Engram (topic odd/host-credential-provisioning/tasks)
     después de cada tarea, con el sha del commit.

   AL CERRAR (T12):
   - Gate set completo: check-adr, check-odd-plan, check-vocabulary,
     check-base-integrity --base forgejo/main --all, shellcheck, la suite.
   - Reportá: veredicto por tarea, la tabla de slices probada (slice, commits, corte
     OK/falla, qué checks corrieron), cada check fallido o pendiente, la línea Risk:
     y el siguiente paso — que es tuyo (los cinco pasos human-gated)." The harness keeps one feature document per feature, and splitting the state into `…-fix-round.md` would make the slice cut reconcile two files. This round is therefore T9-T12 + L17 here, and the fresh session reads one document. **Review verdict (parent session, read-only, `7bcfc394..162aea6a`):** the code and the documentation are at merge quality; the delivery plan is not executable as written. Reproduced independently: `check-adr.sh` PASS (109 files/108 rows), `check-odd-plan.sh` PASS, `check-vocabulary.sh` 0 NEW, `check-base-integrity.sh --base forgejo/main --all` PASS, `shellcheck` rc=0 on four files, proof suite 88/0, 19 signed commits, clean tree, no upstream. Confirmed sound: D2 honored in code (`host-mint.sh:28-33`, `nonce_of` at `:170`), structural scope refusals (`:126-140`), CAS in both directions (`host-seed.sh:308-320`), value never in argv (verified against the installed `bao` help: `name=-` reads stdin, `-cas` exists), and a falsifiable suite that caught a real empty-credential defect. **Four findings:** (1) *blocking* — the slice table: slices 2 and 4 are non-contiguous (`f1ccd0eb`=5 vs its fixes at 13/15; `b79941b2`=4 vs 7-10), six commits belong to no slice (`965b9876`, `37450550`, `b1d45854`, `65496a32`, `46c6b4d8`, `162aea6a`), and `6a57bbd8` edits `tests/scripts/test-host-credential-provisioning.sh` (created only by slice 5's `e3a5d85b`) plus `host-seed.sh` (slice 3) — so cherry-picking slice 2 fails at its third commit; no dry-run exists, which is exactly what `AGENTS.md`'s "prove a slice before you cut it" rule catches in seconds; (2) *should-fix* — the `BAO_TOKEN` gate precedes the structural refusals, masking them (four probes all answered "BAO_TOKEN is unset") and inconsistent with `host-seed.sh`; (3) *info* — the drift check is one-directional (`renovate-bot` has a ceiling and no measurement, so it vanishes); (4) *info* — the header's own counts were measured before the commits that corrected them ("2,158 / 17" vs 2,185 / 19).

- L20 (live session, 2026-11-06): the `:443` front door is back (`curl -I https://forgejo.athanor.local` → 200), so close-out step 1 is done. Human drove, agent advised; vault/secrets never printed. Sequence: port-forward up → `eval "$(mise run bao:auth)"` (the one pop-up) → `gt:doctor` red by design (record absent) → `host:mint request` OK (nonce `bcd51f2fb251`) → `host:mint mint` refused (admin record absent — bootstrap order: seed-before-first-mint) → explained `gt:agent` (wrapper materializing `forgejo_admin_token` as `GITEA_TOKEN`; scopes = ceiling six, no existing UI token matched, new UI token `agent-gt-seed` generated) → `host:seed request` refused NOT-absent → diagnosed: `bao kv get` (CLI 2.7.1) 403s on `sys/internal/ui/mounts` even with `-mount=` and even as root (`bao token lookup` proves root); `bao read` bypasses it (`No value found`, rc=2); `kv put/patch/metadata` with `-mount` + relative key succeed (scratch `probe-delme` created v1+v2, then metadata-DELETE 204). Verbatim user pivots: "como proseguimos? dame command chain", "'gt:agent' que es? no entiendo que scopes usar", "ya cree el token, pero ese command tiene que ser successful primero no?", "tiré mal el command?". Outcome: T13 (this commit) repairs the transport; live seed→mint→revoke still pending, now unblocked, still human-run.

- L21 (live session, 2026-11-06, part 2): seed created the record, then rotate re-seeded it with the 7-scope token (`rotated`, v1→v2 — the rotate path is now live-proven). Mint with the pre-T14 token 403'd on the admin route; identity probe (`api user` via `--credential env`) showed `forgejo_admin`, `is_admin: true` — so the route wants a scope, not more adminity. Source check (`api.go` v17.0.1): whole `/admin` group requires `tokenRequiresScopes(Admin)` + `reqSiteAdmin`, POST/DELETE at Write level → bootstrap needs `write:admin` (human-issued exception, never minteable). Two mints (ids 45, 46) returned id with no `.token`; struct check (`user_app.go` v17.0.1): `Token string json:"sha1"` — the value travels as `sha1`, the parser looked at `.token`, and the mock masked it by inventing the schema. Both orphans revoked with recorded DELETEs (D7 holds: no token without a recorded delete). `:9443` dead (000), `:443` serves UI + authenticated API (anonymous `/version` 403s, irrelevant). A burned UI token walked through argv/history/stderr — deleted in UI, history cleaned by the human. Pending at T14 commit: re-run mint via fixed wrapper (same ack `bcd51f2fb251`), then revoke + status + doctor.

- L22 (live close-out, 2026-11-06): confirmation complete through the fixed wrappers — (1) acked mint id 47, value delivered to stdout once with audit fingerprint `39fe7987eb24`; (2) `host:revoke --id 47`, recorded DELETE; (3) property seeded (`created`) then rotated (`updated`, v1→v2) with the 7-scope token. `host:mint -- status`: ceilings shown, drift `forgejo_admin ok`, `renovate-bot` unknown (no measurement, by design). Same ack `bcd51f2fb251` served the mint; the seed/rotate used their own nonces. `gt:doctor` still red on the record read — expected: `gt-harness.sh:103,207` is the parent's file with the pre-T13 `kv get` form, untouched from here; fix belongs to `fix/keepassxc-bao-secrets-cli`. Scrollback/history cleanup (burned token + delivered value visible in terminal) is the human's.
