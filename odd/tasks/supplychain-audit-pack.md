# supplychain-audit-pack — Pack SC questionnaire + first audit instance

Status: Planned. Branch: `docs/supplychain-audit-pack` (base `forgejo/main@62bb1775`).
Scope: docs-only. No cluster writes, no secret MATERIAL, no CI gate changes. Push/PR/merge stay human.

Extends `odd/tasks/cosign-graduation.md` (merged via #331, now in standby per L6: keyless PARKED on negative ROI, SIGNAL gratis stays). This slice does NOT re-litigate T0/T3 and does NOT revive enforcement (T5b/T7-flip/T8 stay PARKED).

## Specs

- S1: "crea un audit para el racionalizador del ODD plan. preguntas y estandares que la documentacion DEBE responder."
- S2: "cual es el functional intent de este subsystem del homelab? que ROI representa su maintenance y deployment? que curva de aprenidjzae y workload demand representa? requiere agentic skills? testing? DEBE existir una human guide .md para usage & arquitectural explicacion? como dev debo estar able de entender TODA implementacion del homelab a nivel funcional y arquitectural, lo 'mecanico low-level' es de 2da precedencia, NO descartable para nada, pero en ese 'realm' hay mucho que puede ser ahorrado por el agente. Con excepcion de fixes CORE que sean muy relevantes, ahi SI quiero los detalles mecanicos. es over-engineering? tenemos una skill, harness integration y/o otra forma de asegurar un audit para evitar over-engineering?"
- S3: "TODAS las preguntas del 'k8s envelope' <- termino que propongo ahora mismo como 'homelab-vocabulary' addition y analisis de 'terminologica-vocabulary.md' como filtro previo. Es decir, si NO existe una definicion upstream estandarizada globalmente en la industria, ahí SI creamos la nuestra en 'homelab-vocabulary.md', si YA existe, descarta la homelab addition. <- este contexto debe ser integrado a la skill de vocabulary!"
- S4: "k8s enveloping seria: 4 stack: storage, security, observability & networking. Helm chart or bjw-s/app-template, PrioriyClasses, etc etc."
- S5: "docs/audits suena genial, implementemos."
- S6: "El 'audit prompt' seria un UNSKIPPABLE step del nuevo workflow." + "este 'audit agentic harness addition' deberia pasar por el 'functionality filter' de esas gentle-shell capabilities? quiza estoy haciendo over-engineering sobre algo que YA se pensó y se implemento mejor en gentle-shell."

## Tasks

- [x] T1 Pack SC definition (`S1,S2,S4,S6`): `.agents/skills/documentation-audit/packs/supplychain.md`, Pack SC (NOT Pack S — S reserved for Storage). Route: inline.
- [x] T2 First audit instance (`S1,S5`): `docs/audits/SUPPLYCHAIN_AUDIT_2026-11-07.md` running Pack SC vs cosign-graduation reality. Route: inline.
- [x] T3 Vocab skill filter (`S3`): upstream-first step 0 in `homelab-vocabulary/SKILL.md`. Route: inline.
- [x] T4 Envelope term (`S3,S4`): `k8s-envelope` proposed entry in `ubiquitous-language.md`. Route: inline.
- [x] T5 Standby note: keyless/T5b/T7-flip/T8 stay PARKED per cosign-graduation L6; this slice feeds a future revisit, it is not a revival. Route: inline.

Route: delegated-direct (3 scouts done: audit-skills, gentle-philosophy, JD/4R/RDD/TDD). TDD mode: inapplicable (docs-only, no runnable deterministic test; proportionate verification = two-pass extract→verify + `check-vocabulary.sh`). Runner: n/a.

## Log

L1: 2026-11-09 — operator authorizes full slice ("crea el worktree con wt switch -c vos, y todo lo demas, autorizado"); branch `docs/supplychain-audit-pack` created via `wt switch --create docs/supplychain-audit-pack --base forgejo/main` (62bb1775); this plan is commit #1. Prior attempt (same 3 files + 2 edits, untracked in `feat/cosign-graduation` worktree) lost on worktree removal — never committed, never merged; this slice recreates them with commit-first discipline. Scouts: CNCF 4-section self-assessment; OWASP SLSA L1-L3 + 5 anti-patterns (sign-but-never-verify, long-lived keys, sign-by-tag, partial provenance, no admission policy) hitting `src-build-verify.yaml:279` (`:latest` tag), `:278` (`--tlog-upload=false`), `:174` (long-lived `COSIGN_PRIVATE_KEY`); sigstore 3-claim verify (signed + Fulcio cert + OIDC identity regexp); in-toto ordered verify + layout expiry; mattpocock two-axis (Standards‖Spec), one-way-door severity, to-questionnaire (ask who answers); JD/4R/RDD/TDD verdict = no duplication (JD explicit-only, 4R code-only, RDD delivery-governance default-on, TDD excludes docs); unskippable fits ONLY at extension layer (`pi.on tool_call block:true`, never skill-only mandate per `docs/skills.md:41`, never unconditional `continue:true`, never mints approval).

L2: 2026-11-09 — slice committed as d837de8f (signed -S -s, tree clean); vocab sweep clean (0 NEW); base-integrity PASS vs forgejo/main. Mirror: Engram topic odd/docs-supplychain-audit-pack/tasks. Push/PR stay human.
