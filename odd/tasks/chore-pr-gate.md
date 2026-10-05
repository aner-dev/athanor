# ODD Chore: PR-gate standard — tea-PR closure replaces wt merge default

**Route:** gentle-orchestrator in a dedicated worktree (branch `chore/pr-gate`, base = current `main` HEAD at launch). Parallel-safe: owns only `.forgejo/PULL_REQUEST_TEMPLATE.md`, `.forgejo/workflows/pr-gate.yaml`, and `docs/conventions/branch-worktree-naming.md` § Worktree rules. No other track owns these paths.
**Authorized by:** user 2026-10-05 (wt merge vs tea-PR rationale session; continuation of decision/worktree-closure-doctrine).
**Launch gate:** L1→L4 baseline recorded; proceed when touched overlays build green + zero NEW failures vs baseline (scoped-gate doctrine — absolute green not required on known-red base).
**TDD:** disabled (manifests + CI YAML). Verification = commands below + Forgejo workflow syntax check, not tests.
**Delivery strategy:** 3 work-unit commits (A template, B gate workflow, C convention fix). Conventional commits only, no attribution.
**Scope constraint:** the three files below ONLY. Explicitly OUT: ADR promotion (convention first — ADR only if this proves load-bearing later), self-approval enforcement (theater for single-dev — green checks + fresh review instead), L6 server-side in CI (needs kubeconfig, never runs blind), secret reads (names only, never values), Headscale/Grafana deployment (this task only dogfoods the flow — Headscale is the FIRST consumer, not part of this task). AGENTS.md + opencode.json untouched (AGENTS.md:48 already mandates tea PR).
**Reference:** `AGENTS.md:48` (tea PR rule); `docs/conventions/branch-worktree-naming.md:33` (contradictory wt merge rule — fix target); `docs/guides/testing-and-validation.md` (L1-L6 vocabulary); `.forgejo/workflows/openbao-ci.yaml` (path-scoped pattern to mirror); `.forgejo/workflows/publish-crds.yaml` (post-merge pattern, do NOT gate on it); `scripts/validate-kustomize.sh` + `scripts/validate-kubeconform.sh` (gate implementations).

## Step 0 — verify inputs (do NOT skip)

1. Contradiction still present: `rg -n "wt merge" docs/conventions/branch-worktree-naming.md` (expected: line 33) and `rg -n "tea.*PR|wt merge" AGENTS.md` (expected: line 48 tea-PR mandate). If already reconciled upstream, STOP and report instead of re-editing.
2. Template still empty: `wc -c .forgejo/PULL_REQUEST_TEMPLATE.md` (expected: 0 bytes). If already filled, diff against proposal below and report.
3. No generic PR gate exists: `ls .forgejo/workflows/` (expected: only `openbao-ci.yaml` + `publish-crds.yaml`). If `pr-gate.yaml` already exists, STOP and report.
4. No other open worktree owns these files (`git branch -a`; if overlap found, STOP and report).
5. Baseline: record `scripts/validate-kustomize.sh` + `scripts/validate-kubeconform.sh` result on base HEAD (pass/fail per overlay — upper layers SKIP what lower layers reject).

If step 0 shows the flow already landed, STOP and report instead of duplicating.

## Delegation mandate (coordinator synthesizes, scouts explore)

- Coordinator owns the synthesis: PR template shape, gate job matrix, convention wording. Scouts explore in parallel only to gather evidence (e.g., one scout inventories `branch-pr` + `chained-pr` global skills for tea/Forgejo mapping gaps; one scout probes Forgejo runner capabilities for `runs-on` labels).
- Scouts return evidence with file:line pointers. Coordinator writes all edits. No scout writes to the three owned files directly.
- If no subagents available (solo run), execute A→C inline in order and record that fallback in the closing report.

## A — PR template (first consumer: Headscale)

1. Fill `.forgejo/PULL_REQUEST_TEMPLATE.md` (minimal Forgejo single-dev — adapt, do NOT adopt global `branch-pr` shape):
   - What / Why (1-3 bullets each).
   - L1→L4 evidence (paste: kustomize + kubeconform result, check-adr result when docs/adr touched).
   - Flux impact (what reconciles on merge; explicitly `No L6 in CI` note).
   - Fresh-review checklist (reviewer confirms: diff read in fresh session, scope matches task, no secret values).
   - Explicitly OUT: linked-issue gate (`Closes #N` optional, never required), `type:*` label mandate (theater at this stage), self-approval checkbox (green checks + review instead).
2. Commit: `chore(ci): define minimal Forgejo PR template`.

## B — PR gate workflow (L2+L3 gate, L1+Linter signal)

1. Create `.forgejo/workflows/pr-gate.yaml` on `pull_request` (all paths — not path-scoped):
   - Job `render`: `scripts/validate-kustomize.sh` (GATE — fail blocks merge).
   - Job `schema`: `scripts/validate-kubeconform.sh` (GATE — fail blocks merge).
   - Job `adr-lint`: `scripts/check-adr.sh` when `docs/adr/**` changed (GATE conditional).
   - Job `lint-signal`: yamllint/yayamlls + kube-linter report-only (SIGNAL — never blocks; `|| true` or `continue-on-error` with report upload).
   - Mirror `openbao-ci.yaml` runner idiom (`runs-on: docker` where kustomize/kubeconform available; verify runner before writing — if docker image lacks tools, pin the image that has them and document why).
   - No `flux diff`, no kubeconfig, no cluster access in any job (L6 never in CI per testing-and-validation guide).
2. Commit: `chore(ci): add L2-L3 PR gate workflow`.

## C — convention fix (resolve the contradiction)

1. Rewrite `docs/conventions/branch-worktree-naming.md` § Worktree rules line 33:
   - FROM: `Merges go through wt merge (squash default).`
   - TO: worktrunk owns worktrees (`switch/list/remove`), closure goes via `tea PR` (push branch, PR with template, green L2+L3, fresh-session review, `tea pr merge` or Forgejo UI, then `wt remove`). `wt merge` reserved for trivial single-commit docs exceptions with explicit justification in the PR body — never the default. Squash message follows Conventional Commits — branch slug SHOULD match commit scope.
2. Commit: `docs(conventions): tea-PR closure replaces wt merge default`.

## Acceptance criteria

- `.forgejo/PULL_REQUEST_TEMPLATE.md` non-empty with the four sections above; no issue-link gate, no label mandate.
- `.forgejo/workflows/pr-gate.yaml` parses (YAML well-formed) and maps 1:1 to L2 GATE + L3 GATE + adr-lint conditional + lint-signal non-blocking; no L6, no secrets printed.
- `branch-worktree-naming.md:33` contradiction resolved; `rg -n "wt merge" docs/conventions/branch-worktree-naming.md` shows only the exception clause.
- Touched overlays build green (kustomize + kubeconform); zero NEW L2 failures vs Step 0 baseline.
- `scripts/check-adr.sh` PASS (no ADR touched — convention only, by design).
- 3 work-unit commits with the messages above.
- Follow-ups (NOT this task): Headscale `feat/headscale` as first dogfood consumer; Grafana track after; ADR promotion only if this standard proves load-bearing or contested.
