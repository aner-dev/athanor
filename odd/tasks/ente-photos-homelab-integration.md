Objective: Curated, progressive references for Ente Photos in this homelab (backup, mobile, multi-user), a Syncthing alternatives/deployment assessment, and a cloud-exit reference.
Branch: principal checkout `main`, documentation-only; no commit, push or PR requested. Delivery: local files + index updates. Checks: markdown structure, link targets, cross-reference consistency; no code tests apply.

## Specs

**S1** — “interesante lo de backup, documentá deeply su backup strategy para entender ese detalle critico y que decision de diseño e implementacion tomamos para trabajarlo.”
Acceptance: `docs/guides/ente-backup-strategy.md` explains the three-piece decryption requirement, the CNPG/Barman + `athanor-vault` + `athanor-backups/ente/` decision, and a restore-drill gate.

**S2** — “crea una 'mobile-integration.md' de ente photos, El sistema no se pierde y vamos creando progresivamente una markdown file con el contexto curado y necesario y óptimo para esa interacción. Incluso debería ser quizas una agentic skill?”
Acceptance: `docs/guides/ente-mobile-integration.md` exists as a progressive reference (Android-only per S3), with the 7-tap endpoint flow, account separation, S3/CORS gotchas and verification checklist. Skill creation is a recorded decision, not an unrequested artifact.

**S3** — “NO voy a usar IOS, nunca mas, y no tengo ningun device apple/IOS. y syncthing parece ser el mejor de su nicho, parece un GO de punta a punta del homelab. Pero por las dudas analizar todas sus alternativas y deployment del Hombla. Ya que quizás inclusive debería ser previo a NT, Foros, Deployment. Sync Thing parece muy poderoso.”
Acceptance: `docs/research/syncthing-alternatives.md` compares maintained alternatives with license/mobile/E2EE-at-rest evidence, and `docs/guides/syncthing-deployment.md` states the house deployment shape without authoring manifests. Android-only scope; no iOS recommendation. The tokens “NT, Foros” stay verbatim in the Log and are not expanded into a requirement.

**S4** — “crea una 'multi-user-setup.md' reference sobre ente photos, mismo approach de contexto curado y reference optima para futuras sesiones progresiva.”
Acceptance: `docs/guides/ente-multi-user-setup.md` covers per-person accounts, admin config, CLI quotas, recovery keys, sharing, and R1 compartment rules.

**S5** — “Image Good Y la wiping operation de los services y empresas que mencioné es contexto interesante. Así que busca las documentation files de eso y Engram y si no existen o si existen, créalas o extende toda esa documentación con este nuevo contexto curado, ya que creo que requiere un ODD y sesión Gentle Shell aparte. Sería demasiado workflow para esta hacerlo en paralelo, creo yo. Opinás lo mismo?”
Acceptance: report that no dedicated cloud-exit doc exists in homelab/sysadmin docs or Engram; create `docs/guides/cloud-exit-data-export.md` with the curated export/limits/pipeline context; answer the separate-session question explicitly. No account action, credential use or deletion is performed.

## Tasks

| ID | S# | Route | Status | Evidence |
| --- | --- | --- | --- | --- |
| T1 | S1 | gentle-ai-worker | done | `docs/guides/ente-backup-strategy.md` (76 lines); writer checks 7/7 + parent spot check |
| T2 | S2 | gentle-ai-worker | done | `docs/guides/ente-mobile-integration.md` (64 lines); writer checks 7/7 + parent spot check |
| T3 | S3 | gentle-ai-worker | done | `docs/research/syncthing-alternatives.md` (76), `docs/guides/syncthing-deployment.md` (50); writer checks + parent spot check |
| T4 | S4 | gentle-ai-worker | done | `docs/guides/ente-multi-user-setup.md` (68 lines); writer checks + parent spot check |
| T5 | S5 | gentle-ai-worker + parent patch | done | `docs/guides/cloud-exit-data-export.md` (101 lines); writer checks + parent patch re-verified |
| T6 | S1-S5 | parent inline | done | index rows in `docs/guides/README.md`, `docs/research/INDEX.md`; `MISSING_LINKS: none` across 8 files |

## Log

**L1** — user request, verbatim:

interesante lo de backup, documentá deeply su backup strategy para entender ese detalle critico y que decision de diseño e implementacion tomamos para trabajarlo. 
2: crea una 'mobile-integration.md' de ente photos, El sistema no se pierde y vamos creando progresivamente una markdown file con el contexto curado y necesario y óptimo para esa interacción. Incluso debería ser quizas una agentic skill?

3: NO voy a usar IOS, nunca mas, y no tengo ningun device apple/IOS. 
y syncthing parece ser el mejor de su nicho, parece un GO de punta a punta del homelab. 
Pero por las dudas analizar todas sus alternativas y deployment del Hombla. Ya que quizás inclusive debería ser previo a NT, Foros, Deployment. Sync Thing parece muy poderoso.

4: crea una 'multi-user-setup.md' reference sobre ente photos, mismo approach de contexto curado y reference optima para futuras sesiones progresiva. 
5: Image Good Y la wiping operation de los services y empresas que mencioné es contexto interesante. Así que busca las documentation files de eso y Engram y si no existen o si existen, créalas o extende toda esa documentación con este nuevo contexto curado, ya que creo que requiere un ODD y sesión Gentle Shell aparte. Sería demasiado workflow para esta hacerlo en paralelo, creo yo. Opinás lo mismo?

**L2** — decision 2026-11-24: no agentic skill at this stage. The existing repo pattern keeps static WHAT in guides/research and trigger-based HOW in skills (`.agents/skills/storage/SKILL.md:1-7`, `docs/meta/agentic-learning.md:76`). A skill becomes justified when a repeatable procedure exists (restore drill or Syncthing deployment), not for a curated reference. Recorded in T2's doc.

**L3** — decision 2026-11-24: Ente blobs go to `athanor-vault` (ADR-047:16: personal photos/videos/sensitive documents, strictly offsite-backed), not `athanor-media` (ADR-047:17: scraped/automated media). DB backups go to `athanor-backups/ente/` (ADR-047:15). Explorer suggestion to use `athanor-media` was rejected against the ADR text.

**L4** — scope decision 2026-11-24: the cloud-exit *reference* is written here (T5); the cloud-exit *operation* (exports, credentials, deletions) stays a separate ODD/Gentle Shell session and remains human-gated per destructive-action policy. Answer recorded in T5.

**L5** — 2026-11-24: context backstop fired; three bounded writers launched in one turn with disjoint surfaces; parent kept T6 and the seam check. All writers reported `status: completed`, `Risk: none`.

**L6** — verification 2026-11-24: parent re-ran the structural checks on all six new docs, ran a Python relative-link scan over six docs + two indexes (`MISSING_LINKS: none`), and confirmed `git status` shows only the eight intended paths (6 new docs, feature doc, two index modifications; pre-existing dirty files untouched). No tests/builds apply to documentation. Parent patched the cloud-exit doc with official WhatsApp/retention URLs and `[repo]` tool activity that the writer had conservatively marked unknown; re-verified afterwards.

**L7** — answer to the user's question: yes, the wiping *operation* deserves its own ODD + Gentle Shell session and human gates; the curated reference now exists so that session starts from evidence instead of rediscovery.
