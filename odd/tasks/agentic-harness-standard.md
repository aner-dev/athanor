# Agentic Harness Standard — redesign the local agent harness (plans, session boundaries, drift)

Branch `feat/agentic-harness-standard` from `forgejo/main` `d96f66c9`. Delivery: `feature-branch-chain`, 3 slices. Test runner: none for docs; `scripts/check-odd-plan.sh`, `scripts/check-adr.sh` and `wt hook show` for the mechanical checks.

## Problem

The agentic workflow is conceptually correct but every session boundary is hand-made. The planning session writes the ODD plan and commits it to `main`; the worker hand-writes a "summary prompt" for the reviewer; the reviewer reports findings in prose and the human interprets whether a fix round is needed; the fix round needs another hand-written prompt. Four manual curation steps per feature, paid at the most expensive moment (the highest-context session).

Three independent defects make it worse, all verified with commands:

1. **The mandated ODD document shape is ignored.** `gentle-pi/assets/orchestrator-memory.md` § "Organic feature continuity" mandates a header of 2-3 lines + `## Specs` with numbered `S#` + `## Tasks` (ID, `S#`, route, commit) + `## Log` (`L1` verbatim). Of 95 plans in `odd/tasks/`, 2 carry `## Specs`. `tea-agentic-skills.md` — the most complete — has 22 sections, no `## Specs`, no `## Log`, no `S#`.
2. **A guardrail that never existed is documented as adopted.** `docs/conventions/worktrunk-standard.md` claims `pre-start` (mise trust), `pre-merge` (L2+L3) and `commit.generation` as adopted with `config = .config/wt.toml`. `git show HEAD:.config/wt.toml | wc -c` → `0`; `wt hook show` → `(none configured)`; and **no version in history ever contained those keys** (8 revisions checked, 0 matches), while the file was already empty on 2026-10-02, eleven days before the doc was written. Engram #474 recorded the adoption as done. `worktree-workflow.md` step 3 tells agents to run a gate that does not exist.
3. **Twelve house skills are invisible to the runtime.** Pi discovers skills only at `.agents/skills/` (`docs/skills.md:61`); 12 skills plus 2 agents (pointing at the dead `opencode/muse-spark-1.3-contributor-free` model) live in `.opencode/`. `.atl/skill-registry.md` scans both directories, which is why the loss stayed invisible. `docs/guides/tea-agent-skills.md` points at `.opencode/skills/tea-core`.

## Specs

- **S1** The executable ODD plan is committed as the FIRST COMMIT of its feature branch. No direct commits of executable plans to `main`. This replaces the current `AGENTS.md` exception ("agent MAY commit a new `odd/tasks/*.md` as a single-file conventional commit (no push) immediately after drafting it"), which today leaves local `main` diverged (`main...forgejo/main [ahead 1]`).
- **S2** Draft/backlog tasks with no execution authorized may still land on `main`, batched through a `docs/` branch plus PR where practical (precedent: PR #63, `docs/odd-backlog`).
- **S3** Once the feature is decided, the AGENT creates the ODD worktree and materializes the plan there: validate the slug against the 13-prefix vocabulary in `docs/conventions/branch-worktree-naming.md`, then `wt switch --create <type>/<slug> --base forgejo/main --no-cd`, then write and commit `odd/tasks/<slug>.md` as commit #1. `wt merge`, `wt remove` and bare `git worktree` remain human-only. `--base forgejo/main` is mandatory, not optional: `wt switch --create` defaults to the local default branch, which can carry unreviewed commits.
- **S4** The harness-mandated document shape is required for every `odd/tasks/*.md`. The repo does NOT restate the shape: `docs/conventions/odd-plan-standard.md` LINKS to `gentle-pi/assets/orchestrator-memory.md` § "Organic feature continuity" and declares only the repo's additional required sections (`Authorized scope`, `Delegation mandate`, `Route declaration`, `Applicable checks`, `Delivery strategy`, `Risk classes`, `Base (locked)`, `Close-out contract`). A fill-in skeleton ships as the template; `scripts/check-odd-plan.sh` validates the union.
- **S5** A house skill plus a convention standardize the session handoff: the close-out block shape, the `Risk: item N` line, the curated Engram envelope under topic `odd/<feature>/handoff/<phase>`, publication of the session state, and the next-session prompt emitted deterministically instead of hand-written. The envelope carries a pointer to the tracker plus the delta; it never duplicates the tracker.
- **S6** Every ODD plan carries a mandatory `## Close-out contract` requiring the review summary prompt and the curated Engram save, with the honest-omission rule for purely mechanical tasks.
- **S7** The review session returns a binary verdict `FIX ROUND: YES|NO` plus structured findings, each classified as `defect` / `contract-gap` / `scope-proposal` / `style` / `spec-gap`. `scope-proposal` findings are never fixed in-round (they become new tasks). The re-review is scoped to the fix commit delta, not the whole branch. The fix loop is capped at 2 rounds, and what happens on a second failure is declared.
- **S8** RDD baseline is OFF for this repo, documented as a decision with its alternatives. The agent MAY read risk (`gentle_review` `assess` is read-only, needs no lineage and never mutates review authority) and MUST recommend enabling at PLAN time, once per feature, with its why. The agent may NEVER enable the mode. The closed risk-class list: Cilium CNP/CEC allow-deny semantics; secrets/ExternalSecret/OpenBao refs; RBAC/ClusterRole; `clusters/` Flux entrypoints; `githooks/` and CI gates; version pins that change behavior. The permission to assess with the mode off must be stated explicitly, because `~/AGENTS.md` says "do not start reviews, do not retry, do not reactivate it".
- **S9** TDD applies to `src/**` (real runner, ADR-074) and to guardrails (`githooks/`, `scripts/validate-*`, CI gates) where a deterministic check can fail before the change. It does NOT apply to declarative manifests, where L1→L4 is the verification ladder. Every plan declares `TDD: <state> — <source> — <runner>`.
- **S10** `docs/conventions/worktrunk-standard.md` and `docs/conventions/worktree-workflow.md` must match reality. Either `.config/wt.toml` really configures `pre-start` and `pre-merge`, or both docs stop claiming it and the worktree checklist stops instructing agents to run a non-existent gate.
- **S11** `odd/tasks/` gains an index and a status field so draft vs active vs abandoned is knowable (precedent: `docs/adr/INDEX.md`). The Engram-topic-path confusion is removed: `odd/agent-tooling-hygiene/tasks/agent-tooling-hygiene.md` is a real file materializing what is actually an Engram topic path, alongside 3 empty directories.
- **S12** The two injected ODD layers (global `~/AGENTS.md` harness routing, repo `AGENTS.md` homelab routing) have declared precedence, and the repo layer LINKS to the harness shape instead of restating ODD mechanics.
- **S13** `docs/ai-processing/` (9 files, off the layer map declared in Engram #904) is placed on the layer map or retired.
- **S14** Honest pendings get an aggregate home. Today "live verification blocked" (tea login 403; fix-alerts-pipeline T10) and "Engram mirror pending" (tea-agentic-skills; agent-tooling-hygiene) accumulate with nothing closing them.
- **S15** All house skills live in `.agents/skills/`. `.opencode/` is retired (12 skills, 2 agents, `tui.json`, and the 891-line `_shared/snippets.md` already declared deprecated by `docs/conventions/skill-snippet-assets.md`). The Flux-managed `.agents/skills/catalog*.yaml` boundary is declared. Dead paths in `docs/guides/tea-agent-skills.md` and `docs/conventions/skill-snippet-assets.md` are corrected. A check prevents a house skill from landing outside `.agents/skills/`.
- **S16** The tea/PR flow is unified in one place, end to end (full detail in the `Tea / PR flow refactor` section below). Today it is spread across a guide, a convention, two skills the runtime cannot load, and a PR template.
- **S17** The plan template is re-verified against the harness shape on every gentle-shell upgrade, cross-linked from the existing `.agents/skills/gentle-shell-update-tracker/` skill, so the template cannot silently drift from `orchestrator-memory.md`.

## Tea / PR flow refactor (S16, thorough)

This is a self-contained refactor of the Forgejo/PR area. Verified state and required outcome:

**Verified state (2026-10-20)**
- `tea 0.16.0`, pinned in `mise.toml`. Wrapper: `scripts/tea-forgejo.sh` (SSOT) with a `~/.local/bin/tea-forgejo` shim. It exists because the Gateway `:443` front door answers 403 from Envoy (upstream `cilium/cilium#49297`), so it transparently port-forwards to the in-cluster ClusterIP and drives tea through the `local` login. Flag injection is conditional and probed per subcommand path.
- Logins: `athanor` (default, `forgejo.athanor.local`), `local` (`localhost:3000`), `codeberg`. `XDG_CONFIG_HOME=/home/aner/.config` is mandatory or tea sees zero logins.
- **Blocker:** login `athanor` returns 403 on `/api/v1/user` (token dead in the sandbox) while `codeberg` validates. Consequence: every live `list` returns no rows, and PR creation from an agent session is currently unreliable. This is recorded as an honest pending, never as a green.
- `.forgejo/PULL_REQUEST_TEMPLATE.md` has What / Why / L1-L4 evidence / Flux impact / Fresh-review / Merge notes. **No `Risk:` field**, although the harness mandates the `Risk: item N` line and `bounded-writer-admission.ts` rejects verifiers without it.
- `docs/conventions/pr-standard.md` owns the Forgejo SSOT, the mirror policy and the L2+L3 gates; `docs/conventions/forgejo-pr-body.md` owns the `--description-file` rule; `.forgejo/PULL_REQUEST_TEMPLATE.md` owns the body; `.opencode/skills/tea-pr-workflow/` owns the command procedure — and that skill is invisible to Pi.
- The `branch-name` CI job extracts the 13 prefixes from `docs/conventions/branch-worktree-naming.md` at the BASE ref and fails if the count is not 13, so the convention table is machine-read.

**S16.1** One normative home for the PR flow. `docs/conventions/pr-standard.md` becomes the single entry point and links to the template and the skill; the tea command reference lives only in the skill. No fact lives in two places (Engram #904).
**S16.2** `.forgejo/PULL_REQUEST_TEMPLATE.md` gains a `Risk:` field aligned with the harness line, plus a field for the linked ODD task and its task IDs.
**S16.3** The exact invocation is documented once: fill the full template and pass it with `tea pr create --description-file <file>` (short `-d` loses the template; the web UI autocompletes it only from `main`).
**S16.4** Decide and document who opens the PR: the agent or the human. Whatever is chosen must state the login to use, the XDG prefix, and the 403 reality. If the agent opens it, the plan must name the fallback when the token is dead (hand the human the prepared `--description-file` and the command).
**S16.5** `docs/guides/tea-agent-skills.md` stops pointing at `.opencode/skills/`; the tea skills move to `.agents/skills/` under S15, and the guide's paths and its `T5`/`T6` runbook references are corrected.
**S16.6** The tea skills keep their evidence discipline: every `tea` command cited must have been executed in read-only mode against the real backend, with the observed result pasted. No invented flags — the historical incident (`flag provided but not defined: -login` on `tea runners list`) is why the wrapper probes instead of assuming.
**S16.7** `docs/conventions/forgejo-pr-body.md` is checked for overlap with `pr-standard.md`; if it becomes redundant, it is folded in and the reference removed rather than left as a second home.
**S16.8** The PR flow's verification is executable: a documented read-only check chain (`tea --version`, `tea logins list` with XDG, the `-h` chain for every cited subcommand) that can be re-run to prove the guide still matches `tea 0.16.0`.

## Tasks

- T1 [ ] S10 — Worktrunk hooks: write `.config/wt.toml` with the real `pre-start` (mise trust) and `pre-merge` (L2+L3) hooks, or correct both docs. Verify with `wt hook show`. Route: inline (small, mechanical). **First**: it restores the gate every later agent-created worktree depends on, and the first hook use needs the human's one-time approval.
- T2 [ ] S4, S12, S17 — Canonical ODD plan: fill-in template, `docs/conventions/odd-plan-standard.md` that links the harness shape, and `scripts/check-odd-plan.sh`. Route: delegated. Lands before T3-T10 so their plans use it.
- T3 [ ] S1, S2, S3 — Plan-commit policy and agent worktree creation: ADR-088, `AGENTS.md` rewrite (the commit-to-main gate AND the "Worktrees are human-only" rule), and `pr-standard.md` "verified main" → `forgejo/main`. Route: delegated.
- T4 [ ] S5, S6 — Handoff standard: `docs/conventions/agent-handoff.md`, `.agents/skills/odd-handoff/SKILL.md`, and the mandatory `## Close-out contract` in the template. Route: delegated.
- T5 [ ] S7 — Fix-round standard: reviewer verdict contract, finding classification, delta-scoped re-review, 2-round cap. Route: delegated.
- T6 [ ] S8, S9 — ADR-089 (RDD/TDD baseline), the closed risk-class list, and the recommend-at-plan-time mechanism. Route: delegated.
- T7 [ ] S15 — Skills migration to `.agents/skills/`, retire `.opencode/`, fix the dead doc paths, add the placement check. Route: delegated, one work-unit commit per skill family.
- T8 [ ] S11, S13, S14 — Tracker hygiene: index and status for `odd/tasks/`, remove the Engram-shaped directories, place `docs/ai-processing/` on the layer map, create the pending register. Route: delegated.
- T9 [ ] S16.1-S16.8 — Tea/PR flow refactor. Route: delegated.
- T10 [ ] S12 — Layer precedence declaration in `AGENTS.md`; folds into T3's rewrite. Route: inline.

## Delegation mandate (repo hard gate)

This feature touches 6+ areas (AGENTS.md, ADRs, conventions, skills, a check script, a 12-skill migration, the tea area). The coordinator writes ZERO edits before parallel scouts return `file:line` evidence; scouts return evidence only and the coordinator synthesizes. One writer at a time in the worktree. Per-action workers (checks, validations) are fresh and do not change the route.

## Applicable checks

- `scripts/check-odd-plan.sh` on every plan written or edited by this feature (self-referential from T2 onward).
- `scripts/check-adr.sh` PASS for T3 and T6 (status vocabulary, exactly-one-status, bidirectional links, INDEX-vs-file consistency).
- `wt hook show` shows the configured hooks after T1.
- `mise install --locked` green (or a documented pre-existing global-only failure).
- `git status --porcelain` shows only authorized files.
- Every `tea` command cited by S16 executed in read-only mode with the observed result pasted; no invented flags.
- Overlays touched (if any): `kustomize build` + `kubeconform -strict`. This feature touches no manifest, so L2/L3 are expected no-ops; state that rather than claiming a green.
- The ~400 authored-line heuristic is planning-only (additions plus deletions): never a cap, stop, split trigger or RDD trigger. No line gaming.

## Close-out contract (S6, mandatory)

- [ ] At each task close: emit the handoff envelope (Engram `odd/agentic-harness-standard/handoff/<phase>`) with the close-out block and the `Risk: item N` line.
- [ ] At feature close: emit the review summary prompt for a fresh review session, deterministically, not hand-written.
- [ ] The curated Engram save is mandatory whenever a decision, deviation or finding occurred; omit it only for a purely mechanical task and say so.
- [ ] Update the Engram mirror of this document (`odd/agentic-harness-standard/tasks`) and the visible `todo` projection together with the file.

## Delivery strategy

`feature-branch-chain` (agreed), three slices grouped by axis so each PR is reviewable alone:

| Slice | Tasks | Axis |
|---|---|---|
| 1 — Foundation | T1, T2, T3, T10 | the plan/commit/worktree/precedence axis |
| 2 — Session boundary | T4, T5, T6 | handoff, fix round, RDD/TDD decision |
| 3 — Hygiene | T7, T8, T9 | skills migration, tracker hygiene, tea/PR flow |

Forecast: 2 ADRs, 2-3 conventions, 2 skills, 1 check script, a 12-skill migration and several doc corrections — well over 400 authored lines. Slice 1 is a prerequisite for 2 and 3 because their plans use T2's template. Push, PR creation and merge remain human decisions.

## Rollback

- T1: `git checkout -- .config/wt.toml` (and `wt config approvals` unaffected, since no hook was approved yet).
- T2: `git checkout -- odd/TEMPLATE.md docs/conventions/odd-plan-standard.md scripts/check-odd-plan.sh`.
- T3: `git checkout -- AGENTS.md docs/conventions/pr-standard.md docs/adr/088-*.md docs/adr/INDEX.md`.
- T6: `git checkout -- docs/adr/089-*.md docs/adr/INDEX.md`.
- T7: `git checkout -- .agents/skills .opencode docs/guides/tea-agent-skills.md docs/conventions/skill-snippet-assets.md`.
- T9: `git checkout -- .forgejo/PULL_REQUEST_TEMPLATE.md docs/conventions/pr-standard.md docs/guides/tea-agent-skills.md`.
- This tracker: `git checkout -- odd/tasks/agentic-harness-standard.md`.

## Log

- L1 (user, verbatim, 2026-10-20): "Enfoque de esta session: read-only explore y analisis arquitectonico y de workflow multi-agentico + estandarizacion and improvement de harness y config local (y quiza global). \n\nA: estoy usando gentle-shell al pie de la letra en terminos conceptuales y de workflow multi-agentico. \nEncuentro patrones repetidos en mi workflow. Siempre empiezo con una sesion read-only de explore y planning, analisis arquitectural, explicacion didactica y aprendizaje. Aprender conceptos nuevos, tomar decisiones, crear ADRs, etc. Toda la feature y lo que conlleva es planeado y 'fixed'.  \nB: Luego ese agente crea el plan ODD en odd/tasks/.md y lo commitea aca en main. B1: Esta es la primer regla que necesito analizar y crear el estandar: main SOLO recibe commits y changes de planes ODD, nada mas. <- quizas dirías que esto es suboptimo y que main NUNCA deberia recibir ningun commit o change directo, por eso requiero analisis.\nB2: algo mas como 'B2' que no estoy analizando? \nC: Luego sesion fresca de worker que ejecuta (output tokens) ese plan ODD en el nuevo worktree creado con 'wt switch --create <feat/name>'. Pero, siempre tengo que repetir, con contexto 'curado', el que me de un 'summary prompt' de su trabajo asi se lo paso al reviewer en OTRA sesion fresca, y que haga save en engram; contexto repetido que creo que deberia ser estandarizado e integrado como harness (una skill + conventions quizas?). \nD: normalmente, el trabajo del worker no es 100% infalible, y el reviewer me señaliza fixes requeridos y a veces cambios o refactores significativos, y OTRA VEZ necesito gastar tiempo, tokens y energía mental innecesariamente en crear un prompt para que analize una 'ronda ODD de fix' en otra session. Entonces seria otro improvement que puede incluirse 'curadamente y filtradamente' en el harness. \nE: el fix termina, re-review y creacion final de PR. Ya implemente un 'feat/tea-agentic-skills' que integro 2 agentic skills y docs, pero que quiza necesita un read-only analysis con respecto a este 'harness session' que estoy planeando. \nF: RDD y TDD son especificaciones bastante interesante de gentle-ai y gentle-shell, pero que hasta ahora no he venido usando. Parecen ser mas 'suitable' para flujos largos de repos tipo 'software engineering' donde mucho codigo (cantidad) es requerido, y entiendo que en mi proyecto conllevaria, al menos en la mayoría de worktrees y flujos ODD que he venido implementando, un ROI negativo en terminos de tiempo y tokens por el valor que me da. Aun así, hace un analisis de esto, quiza deberiamos 'setupear' una reference para CUANDO usarlos y un re-analisis de su ROI para un repo homelab como este. \nG: algo que quiza este olvidando? estoy olvidando quizas fases fundamentales de gentle-shell o gentle-ai? cambios en AGENTS.md? etc."
- L2 (user, verbatim, 2026-10-20): "TODOS los fixes, refactores y cambios que se necesiten tanto en el AGENTS.md y demas conventions, indexes y 'harness' del repo, los apruebo. No tengo problema en eliminar reglas previas, este worktree tiene exactamente ese core intent, rediseñar todo el harness local."
- L3 (user, 2026-10-20, correcting the agent): the human meant they would switch to a worktree ALREADY CREATED BY THE AGENT. Standardize that once the feature is decided, the agent runs `wt switch --create <feat/name>` and writes and commits `odd/tasks/*.md` itself. Agent agreed: splitting plan creation from worktree creation would require a context transfer at the most expensive moment, which is the problem this feature exists to solve.
- L4 (user, decisions, 2026-10-20): slug `feat/agentic-harness-standard`; 3 slices; hooks first; the skills migration stays in this feature. The user also asked for a thorough, explicit tea section as a task (S16/T9) and agreed to the convention plus `check-odd-plan.sh`.
- L5 (evidence, ODD shape standard, verified 2026-10-20): the standard EXISTS and is mandated. `gentle-pi/assets/orchestrator-memory.md` § "Organic feature continuity" defines the 4-part shape; the harness authors' reference implementation is `/home/aner/workspaces/gentle-shell/odd/tasks/2180-model-source-task-record.md` (header 2 lines, `## Problem`, `## Specs` S#1-S#7, `## Tasks` T1-T4 with `S#`/route/commits, `## Log` L1-L9); and `tests/odd-routing-contract.test.ts` in both repos asserts the INSTRUCTIONS are delivered, not the documents. The repo ignores it (2 of 95 plans). Drift mechanism: the repo `AGENTS.md` has its own ODD section describing delegation mechanics and never mentions the document shape, so the repo layer dilutes the harness layer by omission. Decision (L4, point 2): do NOT copy the shape into the repo; link it and declare only the repo's delta, because a template is a fill-in INSTANCE while the shape is a SPECIFICATION — different artifacts, and a copy would rot.
- L6 (evidence, worktrunk drift, verified 2026-10-20): `docs/conventions/worktrunk-standard.md` documents `pre-start`, `pre-merge` and `commit.generation` as adopted capabilities with `config = .config/wt.toml`. Reality: `git show HEAD:.config/wt.toml | wc -c` → `0`; `wt hook show` → `(none configured)` in both user and project scope; and **no historical version ever contained those keys** — all 8 revisions of the file return 0 matches for `pre-start|pre-merge|commit.generation`, and `b3d26c37` (which emptied it) is dated 2026-10-02, eleven days BEFORE `worktrunk-standard.md` was written on 2026-10-13. Engram #474 recorded the adoption as done. This is a recorded false completion, not a regression.
- L7 (evidence, plan-commit policy, verified 2026-10-20): ROI of PR-per-plan is negative. `.forgejo/workflows/pr-gate.yaml` is explicitly not path-scoped and runs 6 jobs; `scripts/validate-kustomize.sh:19` walks `apps clusters infrastructure` unconditionally; no mise task creates PRs (only `scripts/tea-forgejo.sh`); and push/PR/merge remain human decisions. Making a plan PR cheap would require CI path filters, trading a real safety property for convenience. Mecanismo C (plan as commit #1) needs no extra PR, no extra merge, no extra CI, and lets the git-hardening hard wall in Engram #903 stay intact: the `AGENTS.md` exception is deleted rather than the guardrail weakened.
- L8 (evidence, ADR numbering, verified 2026-10-20): highest ADR on `main` is 086. ADR-087 is taken in-flight by `refine/base-integrity-gates` (PR #77) per Engram #903. This feature therefore takes ADR-088 and ADR-089. Filename wins on conflict and numbers are never reused (ADR-053 §5), so the state of PR #77 is re-checked before committing ADR-088.
- L9 (process, worktree creation, 2026-10-20): this worktree was created by the agent with `wt switch --create feat/agentic-harness-standard --base forgejo/main --no-cd`, exit 0, path `~/workspaces/homelab.feat-agentic-harness-standard`, HEAD `d96f66c9` (= `forgejo/main`), `mise trust` reports no untrusted config. The local `main` remains `ahead 1` (`efae503f`, the rclone draft task) and was deliberately NOT used as the base. T1's `pre-start` hook does not exist yet, so this one worktree was trusted manually; from T1 onward the hook does it.
- L10 (open, honest pendings): the tea `athanor` login returns 403, so no live `tea` mutation (PR create, merge) can be verified from an agent session until the token is restored. The Engram mirror of this document is created at the time of this commit; if a later update fails to mirror, it is marked pending in the tracker rather than claimed.

## Progress

- 2026-10-20: planning session (read-only) produced this plan; worktree created by the agent; plan committed as commit #1. Next: T1 (worktrunk hooks), then T2.
