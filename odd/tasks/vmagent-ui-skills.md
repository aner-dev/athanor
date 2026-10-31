# feat/vmagent-ui-skills — ODD feature document (Step 0)

Objective: three tracks, one worktree, sliced commits, single PR. T1 exposes the embedded vmagent UI internal-only (same route+CNP pattern as vmui, ADR-106 lane shape) plus ADR-107 carrying the CORE rationale. T2 builds the "queries professor" skill (+human guide) from official sources with live-tested starter queries. T3 pilots the capacity inventory (generator script + snapshot doc + analyst skill) scoped to the VictoriaMetrics plane. Work executes in this worktree on `feat/vmagent-ui-skills`, never in the principal checkout.

Problem: (a) vmagent's scrape-debug UI (`/targets`, `/service-discovery`) is reachable only via port-forward while vmsingle's vmui is already on the gateway — asymmetric ops access to the two halves of the split (vmagent scrapes → vmsingle stores); (b) MetricsQL know-how lives in chat history, not in a repo-readable skill — every investigation re-derives rollup/window/gap rules; (c) allocation-vs-capacity-vs-usage has no repo record — the ROI/fit question ("does X fit in 8h/28GB?") is answered by hand each time.

Why: T1 closes the ops-visibility asymmetry with ~zero resource cost (UI embedded in the vmagent binary — no new pod/image/storage/secret) and records the deploy rationale where hirers read it (ADR-107). T2 converts two sessions of hard-won MetricsQL debugging (instant-vs-range, `last_over_time`, empty-targets-by-design) into a durable teaching artifact. T3 proves the manifest-generated inventory method on one plane before expanding cluster-wide.

Scope: T1: one HTTPRoute + one CNP lane under `infrastructure/controllers/extended/observability/victoriametrics/base/networking/` + `docs/adr/107-*.md` + INDEX row. T2: one SKILL.md (+ optional `docs/guides/` companion) + starter queries validated live. T3: one generator script (`scripts/` or mise task) + one snapshot doc + one SKILL.md, VM-plane only. Out of scope: public exposure of any UI (anti-pattern, see ADR-107); cluster-wide capacity expansion (follows only after T3 proves the method); vmauth/OIDC (noted as future, not built); any workload resource changes.

Constraints:
- forgejo canonical; no pushes to github/origin mirrors; no PRs against them.
- No secret values in code or logs. SOPS/teller files untouched. Name refs only.
- No cluster mutation from CI; L6 never runs in CI. `kubectl`/port-forward/curl reads allowed from a host with LAN path; no `kubectl run` test pods from agent shells.
- Branch `feat/vmagent-ui-skills` is private until PR: rebase allowed (`git merge --ff-only` still preferred for alignment Ves? no — private branch: rebase OK per repo rule 4); never rewrite after push.
- Worktree rule: implementation commits happen HERE; the principal checkout only carries main. Never `wt merge`/`wt remove` (human-owned).

Authorized scope: this tracker; in-worktree edits to the T1 networking surfaces, docs/adr/107 + INDEX, T2 skill (+guide) files, T3 script + snapshot doc + skill. Out-of-scope edits need a new user decision.

Acceptance criteria:
- T1: `curl -k https://<vmagent-host>.athanor.local/targets` → 200 with vmagent target table (post-merge, Flux-reconciled); CNP lane mirrors ADR-106 shape; gates green (render, kubeconform scoped, check-adr 7/7, base-integrity).
- T2: SKILL.md loads via registry path; a cold verifier answers the 5 original vmui questions using ONLY the skill; every starter query returns live data (evidence pasted, not claimed).
- T3: script regenerates the VM-plane inventory from manifests with zero hand edits; snapshot doc checked in; skill answers "does runner capacity=3 fit?" with numbers.
- All tracks: work-unit commits sliced per track; single PR `type:feature` with template body; merge + post-merge live verify stay user-gated.

Applicable checks: `kustomize build` per touched base, `scripts/validate-kubeconform.sh` scoped, `scripts/check-adr.sh --base forgejo/main`, `scripts/check-base-integrity.sh --base forgejo/main --all`, live curl probes (human/LAN host), skill cold-read verification.

TDD: off. Source: infra + docs/skills authoring; no test runner configured. Ordinary functional checks only. No lifecycle evidence invented.

## Specs (verbatim user strings, never summarized)

- **S1** "2 set of tasks en el mismo worktree donde despleguemos VMAgent UI" — T1 deploys the vmagent UI internal-only in THIS worktree alongside the two skill tracks; sliced commits per track, one PR.
- **S2** "el feedback que me diste sobre el ROI de exponer la VMAgent y la 'no practice' fue muy bueneo, debemos documentarlo en algun lado como un rationale" + "es parte CORE de VM setup, y relevante para hirers" — ADR-107 carries: embedded zero-cost, internal-ops-debug prod practice, internal-only auth posture, public-own-UI anti-pattern (config leak), portfolio via official playground + screenshots.
- **S3** "crear una referencia de resources para cada 'modulo' que exponemos y desplegamos de victoriametrics, y hacer eso con TODOS los operators del cluster y apps!" — T3 pilots VM-plane only; cluster-wide expansion follows ONLY after the method is proven (no big-bang inventory).
- **S4** "quiza deberiamos encapsular la activacion de este 'docs/.md' file en una SKILL.md tambien? E incluso AGENTS.md?" — Decision (locked): SKILL.md YES (repeatable agent procedure); AGENTS.md NO (boundaries doc, not data); `docs/resources/` NOT YET (one doc + one script first; directory when the family grows).
- **S5** Skill scope (recommendation, confirm at T2 start; fallback skill-only): "profesor de queries" = ONE skill (connection map incl. what's-empty-where-and-why + MetricsQL must-knows + vmui lab script + live-tested starter queries + anti-patterns) + human companion guide (same curated material, near-free).
- **S6** Delivery: work-unit commits sliced per track on this branch (branch type `feat/` → commit type per file: `feat` infra, `docs` ADR/skill-docs; label `type:feature`); push/PR/merge user-gated, never from the execution session.

## Tasks

- T0 [x] S6 — ODD doc written, mirrored, committed as branch first commit. Route: inline (parent).
- T1 [ ] S1+S2 — vmagent UI route+CNP (mirror ADR-106 lane shape; hostname + container ports from LIVE pod spec/Service evidence, never assumed — vmagent default `:8429` to confirm) + ADR-107 (Accepted) + INDEX row + gates. Route: delegated writer (infra, mirrors vmui slice 1:1).
- T2 [ ] S5 — queries-professor SKILL.md (+human guide) from Appendix evidence; close the 3 flagged gaps (vmauth#security body, implicit-conversions prose, template licenses); starter queries tested LIVE via API before entering the doc; cold-verifier pass required. Route: delegated writer + independent verifier.
- T3 [ ] S3+S4 — capacity generator script + VM-plane snapshot doc + capacity-analyst SKILL.md; answers the fit question with numbers. Route: delegated writer.
- T4 [ ] S6 — fresh-session review of the full diff, user-gated push + `tea` PR (`type:feature`) + merge + post-merge live verify. Route: n/a (human + reviewer).

## Evidence appendix (fetch scout 2026-10-31, task mvwioylc-4-ty71 — read this, don't re-fetch)

- MetricsQL must-teach (https://docs.victoriametrics.com/victoriametrics/metricsql/): rate/increase look back pre-window, no extrapolation, NaN stripped, names kept for meaning-preserving funcs; omitted `[d]` auto-set from step (`1i`/`$__interval`); `keep_metric_names` fixes duplicate-series; `default`/`if`/`ifnot` gap-fill (no PromQL equivalent); bare selector auto-wrapped in `default_rollup` (staleness-aware) vs `last_over_time` (plain last sample).
- vmui lab (https://docs.victoriametrics.com/victoriametrics/single-server-victoriametrics/#vmui): Query (instant@range-end) vs Raw Query (raw samples) vs Explore (Metrics/Cardinality/Top/Active via `/api/v1/status/top_queries`, `/api/v1/status/active_queries`) vs Tools (trace checkbox → export → Query Analyzer); autocomplete ctrl+space; Ctrl+↑/↓ history; Step override.
- Skill templates (fetch raw): VM `vm-trace-analyzer` (frontmatter name/description/allowed-tools + trigger list + Step-0 scripts + phased steps + report template + single-pattern rules) × gcx `debug-with-grafana`/`investigate-alert` (scope-and-safety first, least-cost evidence, early-exit, UTC bounds, output templates). Imitate structure, don't copy text (licenses UNVERIFIED — check before quoting).
- Cardinality vocab (https://docs.victoriametrics.com/victoriametrics/keyconcepts/): series = name + label set; every volatile label value = new series; defaults max 40 labels/series, 4KiB values.
- Capacity verdicts: kube-capacity (closest live CLI fit table); kube-resource-report (closest generated-doc precedent, but runtime-scrape); OpenCost/Kubecost TOO HEAVY for single-node (static price + manifest totals suffice); NO exact precedent for manifest→checked-in-md (novel — cite adjacent, claim honestly).
- Auth re-verify: vmagent `/-/reload` + `-reloadAuthKey`/`-configAuthKey` (override `-httpAuth.*` since v1.102.0-rc2) VERIFIED; **vmauth#security body UNVERIFIED** (re-fetch `.../vmauth/#security` with offset in T2).
- Cost: UIs embedded in binaries (vmui compiled into server; vmagent UI dies with `-httpListenAddr=''`); expensive part is QUERIES (cardinality), gate with vmauth limits + `-search.max*`.

## Log

- L1 (user verbatim, 2026-10-31): "Me gustaria que ahora empeices el fetch read-only en internet para ambas skills y docs ideas: el 'queries professor' anterior y este 'resources cluster reference'; planificalos y añadilos al ODD del worktree que creemos. Quiero que sean 2 set of tasks en el mismo worktree donde despleguemos VMAgent UI, te parece bien?" + "el feedback que me diste sobre el ROI de exponer la VMAgent y la 'no practice' fue muy bueneo, debemos documentarlo en algun lado como un rationale que tuvimos en cuenta al desplegar esto, es parte CORE de VM setup, y relevante para hirers que lean el repo." + "algo en engram para guardar? o eso es mas para decisiones de ejecucion y todo esto es puro .md y planning?"
- L2 (decisions locked pre-execution): triple-track single worktree CONFIRMED (sliced commits); ADR-107 slot (107 free on forgejo/main); Engram policy restated — .md is SSOT, Engram holds decision pointers + execution state; durable planning decisions ARE saved.
- L3 (open items for execution session): confirm T2 scope (recommendation: skill + human guide; fallback skill-only); confirm vmagent hostname (recommendation: `vmagent.athanor.local`, decide against mold precedent in-worktree); container ports + Service name from LIVE evidence only.
