# ODD Refine: single-origin transit token — remove the wall-paper password

**Route:** gentle-orchestrator in a dedicated worktree (branch `refine/openbao-seal`, base = current `main` HEAD at launch). Parallel-safe: owns ONLY the seal stanza + transit bootstrap script + rotation runbook + the autounseal ADR. Zero overlap with parked tracks. STARTS ONLY after `fix/openbao-transit` is green and tea answers (restoration first, redesign second — never redesign a patient still bleeding).
**Authorized by:** user 2026-10-06 (approved single-origin direction; literal `"transit-root-token"` in git + tofu-dynamic via Secret proven as two origins that match only by accident).
**Launch gate:** `fix/openbao-transit` CLOSED (openbao 1/1, ESO Ready, runner registered, PR #1 jobs firing). Starting earlier rebuilds the roof while the foundation is wet.
**TDD:** disabled. Verification = manifest inspection + review, not tests.
**Delivery strategy:** 2 work-unit commits (A rewire + runbook, B ADR). Conventional commits only, no attribution.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (seal stanza consumers, bootstrap script paths, SOPS usage precedent in repo), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** ONE token, ONE origin, LOUD bootstrap, written rotation. Explicitly OUT: the emergency restore itself (other track), any values redesign beyond the seal stanza + bootstrap script, ESO as token delivery (circular by construction — ESO reads the store the token opens), parked tracks' files, secret VALUES (ceremony with the user, names/paths only on the record). AGENTS.md + opencode.json untouched.
**Reference:** `helm-release.yaml:189` (the literal — the wall paper); `transit-deployment.yaml:44-49,84-90` (the envelope + bootstrap); repo SOPS+Age standard (AGENTS.md secrets constraint — the envelope already exists, use it); skill `adr-author` + ADR-053/055 (the ADR is authored here, not before); skill-to-be `openbao-secret-ops` (this redesign is its first consumer's evidence).

## Step 0 — verify inputs (do NOT skip)

1. Restore track CLOSED: openbao 1/1 stable, ESO Ready, tea green (if not, STOP — wrong order, go heal first).
2. Origins still two: `rg -n "transit-root-token"` (expected: the literal, still there) and the Secret origin (expected: still separate). If someone already unified them, STOP and report instead of re-editing.
3. SOPS precedent in repo: one encrypted values example that this design copies (record path — no new crypto invention).

## A — one origin + loud bootstrap + runbook

1. Single origin: the Secret `openbao-transit-token` becomes the ONLY source. Main stops saying the value and starts READING it (SOPS-encrypted value per repo standard, or file-mount + entrypoint render — decided in-track with the chart in hand, SOPS default). The literal leaves git (prove with `rg` zero hits afterwards).
2. Delete `tofu/openbao/base/transit_autonseal.tf` (note the `autonseal` typo fossil — file dies anyway): its `random_id` generator would be a SECOND origin beside SOPS. Sequenced migration, never flag-day: SOPS-managed Secret live first → verify both sides read it → `tofu state rm` the two resources → delete file → apply → prove with a transit rollout restart. (Correction to an earlier claim: this file does NOT violate ADR-046 — that ADR purged the EXTERNAL secondary transit server (`transit_unseal.tf`, provider aliases), this one is local token plumbing. It dies for single-origin reasons, not ADR-046 reasons.)
2. Bootstrap goes loud: the `|| true` masking the key/policy/token creation becomes explicit failure (non-zero exit, visible CrashLoop reason instead of a downstream 403 mystery).
3. Rotation runbook (docs, user-executed ceremony): generate once (user, KeePassXC backup) → write ONE place → transit learns new ID → main follows → revoke old → verify both sides. Overlap window mandatory, never flag-day.
4. Commit: `refine(openbao): single-origin transit token with rotation runbook`.

## B — ADR the workflow (decisions from evidence, not before)

1. Via `adr-author`: seal topology (main+transit, who holds what), token lifecycle (birth, where it lives, rotation), failure modes lived (this 403 + the masked bootstrap), why-not-ESO (circularity proof in one paragraph).
2. `scripts/check-adr.sh` PASS (file + INDEX atomic).
3. Commit: `docs(adr): record autounseal single-origin design`.

## Acceptance criteria

- `rg -n "transit-root-token"` returns ZERO hits outside the ADR/TIL history telling the story.
- Both sides provably read the same origin (two file:line pointers, one Secret).
- Bootstrap cannot fail silently (code path inspected + stated).
- Rotation runbook exists with user-ceremony steps marked un-skippable.
- `check-adr.sh` PASS.
- Follow-ups (NOT this task): skill `openbao-secret-ops` (this redesign is its evidence); kernel unhold once fixed Cilium lands; `openbao-ci` `runs-on: docker` label mismatch (separate fix/).
