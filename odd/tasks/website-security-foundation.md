# Website security foundation (pre-operator) — ODD task doc

**Status:** PLAN ONLY (2026-10-28). Implementation NOT authorized by this document: execute under operator order in a parallel worktree. Push, PR creation and merge remain operator orders.
**Parent context:** cybersecurity arm of `feat/portfolio-site` (site is live skeleton, content TODO). Decisions already taken and recorded: NO in-cluster policy engine (Kyverno/Gatekeeper deferred — `docs/til/2026-10-28-no-policy-engine-single-user-homelab.md`); edge hardening applied (`docs/guides/cloudflare-edge-portfolio.md`); PSS `restricted` per app namespace is the free baseline.
**Relationship to other trackers (read before touching anything):**
- `odd/tasks/portfolio-site.md` — parent feature (T1–T11); this doc is one arm, not a replacement.
- `odd/tasks/ci-flake-hardening.md` (branch `fix/ci-flake-hardening`, private, T3 blocked on operator push) — touches `pr-gate.yaml` + `ci-workflow-standard.md`. T2 below was gated on that branch; it MERGED as #188 (2026-10-28) — T2 UNBLOCKED. No overlapping edits before.
- `docs/conventions/ci-workflow-standard.md` — verbatim Setup block; new SIGNAL job follows it, never refactors it.
- `.agents/skills/workload-decision-review/SKILL.md` — feeds `internal-app-exposure` (internal-ONLY by contract); T1 hooks alongside, never inside it.

## Objective

Close the pre-operator security flow for public websites: convention checklist + kube-linter CI SIGNAL + CLI trials (Trivy, Kubescape, Prowler) with measured findings. No operators (no trivy-operator, no Tetragon/Falco — Phase 4, trigger-gated per the TIL).

## Scope

- NEW `docs/conventions/website-exposure.md` + 1-line hook in `workload-decision-review/SKILL.md` feeds list.
- `.forgejo/workflows/pr-gate.yaml` — one SIGNAL job (kube-linter), nothing else.
- `mise.toml` pins — ONLY if a trial proves its tool (Trivy first); never speculative pins.
- Trial evidence (findings tables) recorded in Log below. Zero dashboard clicks required.

## Constraints

- TDD: off — manifests/shell without a RED-capable runner; verification by effect (precedent: ci-flake-hardening).
- T2 UNBLOCKED 2026-10-28 (`fix/ci-flake-hardening` merged as #188; same files now free). T1 independent (docs-only, goes first — headscale-access T5 consumes its `website-exposure.md`).
- Shared/pushed branches: merge-only, never rewrite (update-strategy rule 4).
- Pre-push: `scripts/check-base-integrity.sh --base forgejo/main --all` (+ `check-adr.sh` if `docs/adr/` touched).
- Branch born in worktree via `wt` (never principal checkout); remote `forgejo` canonical.
- Secrets: none touched (all scans read-only, no tokens in code/logs).
- Tool installs: mise backends only (`aqua:`/`github:`/`pypi:` or repo-pinned `uv`), scoped host-side during trials; `yay`, `curl|bash` installers and global pipx prohibited (supply-chain + CI feed: CI only resolves `mise.lock`). `mise use` (mise.toml/mise.lock writes) happens in execution-worktree trials T3–T5, never in planning.

## Acceptance criteria

- Convention doc merged; skill hook present; no parallel skill created.
- kube-linter SIGNAL green on its own slice; 3 baseline findings triaged (fix or accept with reason).
- Each trial (T3–T5) ends with a findings table + gate/cadence verdict; no gate wired without a trial.
- No operator installed; no engine re-litigated without a revisit trigger firing.

## Applicable checks

`bash scripts/validate-yaml.sh`, `mise exec -- kube-linter lint <dir>`, real Forgejo runs (durations + status per job), `git status --short`.

## Delivery strategy

ask-on-risk (default). Forecast ~200–300 authored lines (convention + SIGNAL job + pins + docs); one PR unless it exceeds ~400.

## Specs

- **S1** — Operator, verbatim: "antes de seguir con los T*, ciberseguridad. como se que mi configuracion es segura?" + "Voy a exponer VARIOS websites, y en el long-term." Scope driver: multi-site, long-term, systematic — not one-off fixes.
- **S2** — Operator, verbatim: "escuche sobre prowler (https://github.com/prowler-cloud/prowler), deberiamos incorporarlo y/o ejecutarlo de alguna manera en el cluster o algun tool parecido para analizar ciberseguridad?" Trial order resolved: kube-linter (pinned) → Trivy → Kubescape → Prowler (heaviest last).
- **S3** — Operator, verbatim: "podemos decidir que un kubescape o kyverno engine addition es requerido y/o muy beneficioso y ROI de deploy en el cluster" + "habia escuchado decir que kyverno era over-engineering". DECIDED 2026-10-28: NO engine (single-node cost, no multi-dev pressure, webhook bricking risk); PSS + CI lint instead. Recorded in TIL above; do not re-litigate without a trigger.
- **S4** — Operator, verbatim: "mas que hacer fix chicos prefiero que hagas todas las operaciones de no-writing manifests ahora y que crees el ODD, lo ejecuto en un worktree paralelo". Execution routing: operator runs this doc in a parallel worktree; this session only planned (read-only ops + this doc).
- **S5** — Read-only evidence, measured 2026-10-28 (no repo writes): (a) `kube-linter lint apps/portfolio-site/base/` → 3 findings: default-service-account + no liveness/readiness on cloudflared; (b) `mise registry` resolves `trivy → aqua:aquasecurity/trivy`, `kube-linter → aqua:stackrox/kube-linter`, NO shorthand for kubescape/prowler. INSTALL TRIAL 2026-10-28 (host-only, zero repo writes, job 3m12s): `mise install aqua:aquasecurity/trivy` → 0.76.1 ✓ (`--version` verified); `mise install aqua:kubescape/kubescape` → 4.0.16 ✓ (explicit aqua path resolves, no `github:` fallback needed); `mise exec -- uv tool install prowler` → FAILED (numpy 2.2.6 source build, ninja subcommand failed; needs build env or prebuilt wheel — T5 must solve or defer). Execution pins: `mise use aqua:aquasecurity/trivy@0.76.1`, `mise use aqua:kubescape/kubescape@4.0.16`, prowler TBD in T5; (c) `pr-gate.yaml:177` already installs kube-linter in the L2 toolchain (`mise install --locked ... kube-linter ...`); (d) workload-decision-review feeds `internal-app-exposure`, hook point for T1 confirmed.
- **S6** — Boundary, decided: pre-tetragon/trivy-operator flow ONLY. Runtime layer later: Tetragon over Falco (Cilium-native). Revisit triggers: 3+ dynamic workloads, 2 consecutive admitted-bad-deploys, or agents bypassing CI.

## Tasks

- **T1** — Convention `docs/conventions/website-exposure.md` (checklist: PSS labels, CNP lanes, edge ref, TLS via gateway, security.txt, CI lint) + 1-line hook in workload-decision-review feeds list + ref from TIL. Links S1,S3. Route: direct-inline (docs-only). Commit: docs commit.
- **T2** — kube-linter SIGNAL job in `pr-gate.yaml` (`continue-on-error: true`, uses L2 toolchain line 177, zero new installs) + triage of the 3 S5 findings. UNBLOCKED 2026-10-28 (#188 merged). Links S1,S5. Route: direct-inline (1 workflow file). Commit: yes.
- **T3** — Trivy trial: pin `aqua:aquasecurity/trivy` (registry-proven) → `trivy image` on portfolio-site:0.1.0 + `trivy config` on one dir → findings table + gate verdict. No gate wired yet. Links S2,S5. Route: direct-inline. Commit: trial commit (pin + evidence).
- **T4** — Kubescape CLI trial: prove exact install pin (no registry shorthand — research first) → `scan` manifests + live read-only → compare vs kube-linter/PSS → cadence verdict. Links S2,S5. Route: direct-inline. Commit: only if pin added.
- **T5** — Prowler CLI trial: install via uv/pipx (heaviest, Python 3.10–13; repo has 3.13+uv) → `prowler kubernetes` read-only → report-vs-weight verdict. Links S2. Route: direct-inline. Commit: only if pin added.
- **T6** — Periodic cadence decision from T4/T5 evidence (weekly CronJob vs admin-run; documented, no operator). Links S2,S6. Route: direct-inline. Commit: docs commit (with T1 or separate).

## Log

- L1 — Operator, verbatim (origin of this arm): "antes de seguir con los T*, ciberseguridad. como se que mi configuracion es segura? no se supone que bots encuentran 'puntos flojos' en segundos al exponer un port a cloudlflare tunnel en internet si no esta configurado robustamente? escuche sobre prowler (https://github.com/prowler-cloud/prowler), deberiamos incorporarlo y/o ejecutarlo de alguna manera en el cluster o algun tool parecido para analizar ciberseguridad? Voy a exponer VARIOS websites, y en el long-term. Asi que tenemos que analizar si se necesita una robusta 'cybersecurity foundation' en el cluster y COMO implementarla."
- L2 — Operator, verbatim (engine decision request): "entonces, podemos decidir que un kubescape o kyverno engine addition es requerido y/o muy beneficioso y ROI de deploy en el cluster dado este contexto de portfolio site y exponer sitios web?"
- L3 — Operator, verbatim (over-engineering challenge, decided): "habia escuchado decir que kyverno era over-engineering y cumbersome para algunos teams, y que para un single-user homelab lo sería mas todavia. Tengo que eliminar ese sesgo de mi entendimiento? o realmente podriamos ahorrarnos a kyverno? ... analizá de nuevo y da la recomendacion final, integramos kyverno o no? y porque no OPA gatekeeper?" Verdict: neither (TIL 2026-10-28).
- L4 — Operator, verbatim (this doc's authorization): "mas que hacer fix chicos prefiero que hagas todas las operaciones de no-writing manifests ahora y que crees el ODD, lo ejecuto en un worktree paralelo y seguimos planeando OTRO worktree ODD de este portfolio. La cybsersecurity es solo un 'brazo' del feat/portfolio-site"
- L5 — Read-only ops 2026-10-28 (planning session, zero manifest writes): kube-linter baseline (S5a), mise registry resolution (S5b), pr-gate L2 toolchain sighting (S5c), skill hook sighting (S5d). No installs attempted (host tooling untouched); trials T3–T5 prove pins at execution.
- L6 — Install trial 2026-10-28 (operator-authorized, host-only): trivy 0.76.1 ✓, kubescape 4.0.16 via explicit `aqua:` ✓, prowler ✗ (numpy build failure). Side effect found + reverted: newer mise rewrote `mise.lock` (dropped `age` entry, added platform checksums) — reverted via `git checkout -- mise.lock`; clean state proven (`git status` shows only the 3 intended untracked planning docs). Binaries verified (`trivy --version`, `kubescape version`); installs live in host cache only, unactivated (not in any config).
- L7 — T1 done 2026-10-28 (execution worktree, branch feat/website-security): created `docs/conventions/website-exposure.md` (checklist S1/S3) + 1-line hook in `workload-decision-review/SKILL.md` (public-sites pointer, skill untouched otherwise; no new skill, no AGENTS.md edit). Verified: `git status` shows only the 2 intended files, hook diff 1 line, `scripts/validate-yaml.sh` exit 0. Commit: T1 docs-commit atop b9655dda on feat/website-security (see `git log`).
- L8 — T2 triage 2026-10-28: `lint-signal` kube-linter SIGNAL already on main (pre-exists from feat/kube-linter; zero workflow edits needed). Reproduced S5 exactly (`kube-linter lint apps/portfolio-site/base/` → 3 findings on cloudflared). Triage: default-service-account FIXED — new `serviceaccount.yaml` (dedicated SA, no Role, `automountServiceAccountToken: false`; tunnel client never calls the k8s API); no-liveness/readiness-probe ACCEPTED — egress-only process, no local endpoint reflects tunnel health, enabling `--metrics` changes args on the live ingress path with no live verification available; revisit when metrics scraping lands. Verified: kube-linter SA finding gone (2 accepted probe findings remain), `kubeconform -strict` RC=0, `kustomize build` OK incl. ServiceAccount, scoped `validate-kubelinter.sh` exits 0 (report-only by design).
- L9 — T3 Trivy trial 2026-10-28 (pin `aqua:aquasecurity/trivy@0.76.1` via `mise use`; lock surgery: kept trivy-only hunk, reverted unrelated newer-mise churn — dropped `age` orphan, added platform checksums/ids for cli/openbao/forgejo-cli/teller/worktrunk; `mise install --locked` re-verified clean, `trivy --version` = 0.76.1). Findings: `trivy config` on `apps/portfolio-site/base/` → CLEAN, 0 HIGH/CRITICAL misconfigs (10 files incl. new SA + fixed deployment); `trivy image registry.athanor.local/athanor/portfolio-site:0.1.0` → Results: 0 (resolved from local podman storage; minimal static-web-server runtime has no OS/lang layers trivy tracks; secret scan clean). Gate verdict: tool proven, pin kept, NO gate wired (per spec — cadence decision is T6).
- L10 — T4 Kubescape trial 2026-10-28 (pin `aqua:kubescape/kubescape@4.0.16` via `mise use`; same lock surgery as T3 — kubescape-only hunk, churn reverted; `mise install --locked` clean, `kubescape version` = v4.0.16). Findings: `scan framework nsa apps/portfolio-site/base/` → 100% compliance, 0 failed (Critical/High/Medium/Low) across 6 resources; live `scan framework nsa --keep-local` (read-only, nothing submitted) → cluster 66.24%, 85/488 with findings, ALL outside portfolio-site (verified via JSON: 0 failed controls in namespace portfolio-site) — dominated by by-design platform privileges (cilium hostNetwork/privileged, cf. `.kube-linter.yaml` exclusions), N/A cloud-provider controls (bare metal), and operator-only controls (KubeletInfo needs the operator — out of scope per S3). Comparison: kubescape agrees with the T2 kube-linter triage on the slice; adds no new action. Cadence verdict: kubescape stays ADMIN-RUN (ad-hoc + pre-exposure-change), NOT a CI gate (red-on-main without an exception baseline; wiring that is operator-scale work, deferred per S3). Revisit on trigger (2nd public site, admitted-bad deploy).
