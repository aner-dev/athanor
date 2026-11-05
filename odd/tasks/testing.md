# feat/testing — standardized test suite for athanor

Status: Active
Branch: `feat/testing` (base `forgejo/main@c2445cad`)
Lane: docs-only (no cluster writes; L1-L4 local checks only)

## Objective

Create `docs/testing/` as the decoupled home for testing doctrine, seeded from the curated gateway-incident context, and close the vocabulary gap for CI terms. No runtime change, no operator, no gate wired in this slice.

## Specs

- S1: "he estudiado el testing y he llegado a la conclusion y/o conocimiento objetivo de que super relevante y REQUERIDO. Ni siquiera lo veo como una 'mejora', si no como un REQUERIMIENTO de un projecto de programacion moderno sea cual sea el landscape."
- S2: "guarda esto como 'philosophical user perspective' o algo así en el e.g. 'docs/testing.md' que creemos como documentacion despues de ersta request."
- S3: "señala este issue una necesidad de mejorar y extender significativamente el apartado del testing del cluster? o no neceasriamente? analizalo tambien independientemente del issue, explore y analisis general y global del cluster para crear una 'standardized test suite' para athanor. ESE es el goal de esta sesion."
- S4: "lee 'k3d-local-dev', ya que hace 'cilium connectivity test', quiza se relacione. Y tambien lee el ODD de 'feat/datapath-debug-harness', se relaciona creo."
- S5: "hay varios dirs en docs/, asi que elegí uno para testing. O quiza es buena idea crear un decoupled docs/testing/."
- S6: "hace read de 'src/portfolio-site' y los ODD de worktrees asociados a el. Ya que habia implementado una 'cybersecurity' worktree que quiza sea funcional para el cluster en si. usaba prowler-cli, habia analizado kubescape y descartado, y usaba trivy, el trivy-operator no recuerdo si era WORTH-IT desplegarlo."
- S7: "con respecto a la cybersecurity, que es parecido pero diferente al 'testing' en si. testing == \"esto anda?\" vs. cybersecurity == \"esto es seguro cuando anda?\"."
- S8: "deberia quiza centrarme mas en SRE y DevSecOps principles en lugar de prowler-cli y ese enfoque? o no necesariamente? es decir, quiza es un orden invertido, y es mejor estudiar OWASP y aplicarlas con DevSecOps practices en vez de prowler-cli e.g."
- S9: "DevSecOps, OWASP Top 10 k8s, añadicion a 'homelab-vocabulary.md' de loss CI terms, <- eso es lo que 'higlighté' mentalmente."
- S10: "hace una cosa: crea los files .md que propusiste ahí y commitealos, y dame un prompt para seguir racionalizando sobre todo este contexto 'curado' en ese worktree en sesion fresca."

## Tasks

- [ ] T1 (S1+S2+S5): `docs/testing/README.md` + `principles.md` — decoupled home decision, testing-as-requirement axiom (Engram obs 1417), gate/signal/planned vocabulary. Route: inline (docs-only).
- [ ] T2 (S3+S4): `docs/testing/validation.md` + `disposable-k3d.md` + `post-reconcile.md` + `continuous.md` — L1-L4 gates (existing), k3d lanes (instant vs disposable-full S6, validate-cnp GATE, connectivity informational per #41979/cli#399), post-reconcile smoke gap (zero-trust fail-open, L6 planned), watchers (kfree_skb + gateway legs, external sink). Route: delegated writer, Allowed edit surfaces: `docs/testing/**`.
- [ ] T3 (S6+S7+S8+S9): `docs/testing/security-cadence.md` — website-security-foundation L9-L12 evidence (trivy 0.76.1 clean, kubescape NSA 100% manifests, prowler deferred, no trivy-operator per Phase-4 triggers), testing-vs-security oracle distinction, SRE/DevSecOps order (threat-model → baseline-as-code → supply-chain → shift-left → admin-run → SLO), OWASP Kubernetes Top 10 mapping with sources, no new gate/operator. Route: delegated writer, Allowed edit surfaces: `docs/testing/**`.
- [ ] T4 (S9): promote `ci-pipeline` + add `gate`/`signal`/`planned` + `validation-vs-testing` entries in `docs/conventions/ubiquitous-language.md` per homelab-vocabulary skill (no duplication elsewhere). Route: inline single-file edit.
- [ ] T5: verify (L2 render of touched docs not applicable — markdown; `scripts/validate-yaml.sh` if frontmatter touched, `git status` clean except intended), commit slice(s) with `git commit -S -s`, record SHAs here. Route: inline.

## Constraints

- Read-only cluster: no kubectl writes, no k3d lifecycle, no Flux apply. Docs-only lane.
- No secrets in docs/code; names only.
- No gate wired, no operator installed, no engine re-litigation without trigger.
- Vocabulary: terms live ONLY in `docs/conventions/ubiquitous-language.md`; skill/AGENTS/docs never duplicate definitions.
- Artifacts default English; conversation Rioplatense Spanish.
- Commits: `git commit -S -s`, Conventional Commits, no AI trailer. Push/PR/merge stay human.

## Acceptance

- `docs/testing/` exists with README + 5 files named above; each answers its contract with file:line or live evidence.
- `security-cadence.md` cites ODD evidence (website-security-foundation L9-L12) + OWASP Kubernetes Top 10 with sources; wires no gate.
- Vocabulary diff touches ONLY the glossary file, follows Pocock schema (Term/Status/Definition/Avoid/Relations/Flagged ambiguity).
- Working tree clean except committed slice(s); SHAs recorded below.

## Log

L1: 2026-11-05 — user created worktree `feat/testing` from `forgejo/main` via `wts -c feat/testing --base forgejo/main`; ordered docs/testing creation + commit + fresh-session prompt in this session (S10 verbatim above). Curated context: postmortem 2026-11-04 + ADR-110 + cilium-datapath-debug skill + odd/tasks/cilium-gateway-upstream L18-L20 + Engram 1410/1415/1416/1417 + website-security-foundation + portfolio-site + slo-portfolio-availability + fix-ci-trivy-helpers.
Commits: d0c41ecf docs(testing): decoupled docs/testing home with security cadence and OWASP mapping (8 files, +293; T1-T3 + OWASP-2025 correction, T4 vocab pending)
L2: 2026-11-05 — T4 done in f4456cd0 docs(vocabulary): promote ci-pipeline to confirmed, add gate/signal/planned + validation/testing as proposed (2026-11-05), glossary-only per skill (no duplication); gateway juice rationalized via testing Relations (kfree_skb + gateway-legs watchers, F1 hubble-ui policy, Tetragon §9 triggers). Sweep: scripts/check-vocabulary.sh EXIT 0, 0 NEW. T5 this closure.
L3: 2026-11-05 — CI-standards research closed (scouts mw3k8vft/mw3k8vfv): no OpenAPI-for-CI exists, no neutral CI glossary SSOT, zero collisions with local glossary. Decisions: (1/1.1) present goal = the ATHANOR CI standard (local standardized patterns); global spec proposal parked as FP-1 in docs/personal/future-projects.md (unpark: ~2yrs production). Practices: A verify-digest ADOPTED (already local, formalization rides image-pipeline lane), D DORA-as-signals ADOPTED (frequency/change-fail-rate/recovery-time, never gates; implementation pending), B SLSA-L1 re-analyzed (adoptable low-cost: pinned deps strong fit, needs custom buildType + predicate schema + T2-graduate; NO standard edit here — owning lane decides), C Scorecard-on-Forgejo scout launched (mw3l33si-3-jzpp) as repo-ODD follow-up, E CIS/NSA study pending operator.
L4: 2026-11-05 — Scorecard scout closed (mw3l33si): NOT natively supported on Forgejo (hosts: GitHub/GitLab/Azure per ARCHITECTURE.md; Gitea issue ossf/scorecard#4209 open+stale; GitHub-mirror workaround not adoptable). Forgejo-native mapping: Branch-Protection → server-side branch rules, audit-only (base-integrity GATE + GPG already cover CI side) → proposed Job B branch-protection-audit as permanent SIGNAL; Token-Permissions → vacuous (Forgejo ignores `permissions:`, WIP forgejo#13079; verify by `rg permissions:` = zero + read-only jobs) → proposed Job A token-hygiene as SIGNAL with GATE promotion path (true-positive trial + green streak). Wiring = separate ODD/PR in platform lane, NOT this slice. Open: Forgejo version re #13079, rule ownership, expectation-file home.
L5: 2026-11-05 — External-standards pack: SIG-Interop VERIFIED ARCHIVED via repo README (deprecated as source; successor = CDEvents + implementation-wg — neither wrong repo nor open question). CDEvents/CloudEvents decoupled to docs/testing/cncf-events.md + README index row (reference-only, glossary untouched). Pre-standards checkpoint TIL docs/til/2026-11-05-organic-security-before-standards.md (baseline forgejo/main@c2445cad, RSS seed kept). Custom SLSA buildType URI agreed; OCI spec NOT vendored (only local oci-*.md + one keda mirror) → vendoring task rides the image-pipeline refining sub-workflow.
L6: 2026-11-05 — Scorecard replication doc landed (worker mw3m0cru, reviewed no-corrections): docs/testing/scorecard-replication.md, 20/20 checks mapped (13 satisfied/substance, 4 N-A-by-design single-operator, 3 gaps platform lane: SBOM path, SECURITY.md, webhook audit). GitHub-mirror Scorecard run REJECTED and documented: mirror-only policy, post-merge only (never gates), score low-by-design (Code-Review/Contributors), split-brain CI for a badge. Search backends verified: no Tavily/Brave default anywhere in harness configs (only qutebrowser human bindings) — per-call selection + saved no-Brave stands; SearXNG self-host formalized as pending (metasearcher nuance: privacy win, partial independence, multi-engine fallback built in).
L7: 2026-11-05 — Replication doc hardened (discarded mirror-run option with benefit/cost/verdict) + RSS convention implemented: TIL contract amended (minimal `tags: [RSS]` frontmatter + `## Operator's words` `[ ]` section = RSS-intended; no retrofit of 70+ files; deviation from proposed `tag: RSS` singular → list form, extensible), checkpoint TIL tagged. Verified: vocab sweep EXIT 0, tag grepable, no tooling touches TIL frontmatter (validate-yaml skips .md).
L8: 2026-11-05 — Cosign graduation rationalized (scout mw3mnsue, sources: sigstore/cosign/SLSA/in-toto docs): verify = sig + digest-match + identity/key (+ freshness only with Rekor); tlog-off loses replay-detection, defensible iff risk-accepted in writing; keyless binds workload-URI identity (Forgejo OIDC→Fulcio open question) and removes the static-key story; SLSA-L2 minimum = signed provenance + pinned builder + source/buildType match; CI-pass binding = in-toto-lite (publish requires test-success artifact, not job order); admission (Ratify/Kyverno-style) stays REJECTED per standing non-goal until CI-time gating is exhausted. 8-item promotion checklist (digest-pin, key-story, Rekor posture, attestation-verify, SLSA-L2, CI-pass binding, enforcement point, stability 10 pushes/2wks) recorded here; OWNING LANE (image-pipeline T2/T4) decides and implements, not this slice.
L9: 2026-11-05 — Career-ROI research closed (scout mw3neo4x): $220k realistic as Senior-SRE TOTAL COMP US-remote (levels.fyi SRE median $205k TC, 2026-11-05; senior-SWE $254k), NOT as base (needs Staff/FAANG L5-6); SRE-vs-security premium unretrieved (Exa 429 — no citable delta, inference only: security pays INSIDE the SRE ladder as scope differentiator, not as parallel ladder); cert rank CKA filter > cloud-architect filter > CKS differentiator > Terraform weak > Security+/CISSP/CSSLP nice-to-have-for-SRE; curriculum OWASP-K8s-2025 (K01-K10, supply-chain now distributed, new K06/K08 edge-relevant) → CIS (what) → NSA/CISA (why/how) → SLSA/in-toto/sigstore → tools; tools trivy-CI + kubescape-periodic high ROI, prowler = theater without cloud footprint. Ranked: (1) SRE/platform depth, (2) security as owned SRE scope, (3) pure AppSec last. Gaps: levels.fyi security median, Pave/H1B bands, posting-corpus cert counts.
