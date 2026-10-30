# ODD Refine: Grafana polish — athanor.local route + storage + CNP + screenshots

**Branch:** `refine/grafana-polish` — worktree `~/workspaces/homelab.refine-grafana-polish`, base `forgejo/main@90191488` (verified: fetched 2026-10-30, `@{u}` == remote).
**Route:** fresh-session agent executes T1–T6 inline or delegated per mandatory triggers below. This session created worktree + task doc only (C0). No push, no PR, no merge without human order.
**Authorized by:** user 2026-10-30 ("si a TODO" on T1–T6; worktree + doc commit explicitly ordered).
**TDD:** disabled (manifests). Verification = `kustomize build` + kubeconform + `scripts/check-adr.sh` per task, k3d-local-dev loop pre-merge (skill), `check-base-integrity.sh --base forgejo/main --all` before any push.
**Delivery:** work-unit commit per task (T1–T6), Conventional Commits, no attribution. Forecast may exceed ~400 authored lines → `ask-on-risk`, `stacked-to-main`. Push + tea PR stay human decisions.

## Specs

- S1 (user, verbatim): "grafana necesita un ODD de refine y terminar de integrarlo. Su HTTPRoute tiene 'homelab.local' e.g. Asi que tira un explore thoroughly y planeemos el ODD. Ya que necesito empezar a sacar screenshots de grafana UI para mi portfolio-site y tener https://grafana.athanor.local reachable everyday"
- S2 (user, scope, verbatim): "el maximo posible, tenemos que refinar y cubrir TODOS los improvemens, additions y refactorings posibles y necesarios con respecto a grafana."
- S3 (user, storage, verbatim): "no es 1 decision de A o B, es un analisis thorough de storage-management. Fetchea docs para estandares del clsuter y fijate el .atl/skill-registry.md y ./agents/skills para cargar los skills para el storage management analysis (deberias haber hecho esto automatico, creo que el harness no está muy optimo!)"
- S4 (user, execution, verbatim): "si a TODO, pero no ejecutes. ejecuto yo con agente en sesion fresca, al final pasame el prompt de ejecucion para ese agent"
- S5 (user, worktree order, verbatim): "pero no creaste el worktree ni commiteaste el odd! eso tenias que hacer"
- S6 (route evidence): `apps/observability/grafana/base/networking/route-http.yaml:13` = `grafana.homelab.local`; only 2 stragglers repo-wide (grafana + atuin). SSOT `*.athanor.local` (`docs/conventions/dns-subdomains.md`). Wildcard DNS (`infrastructure/controllers/extended/networking/blocky/base/config.yaml:88-89`) + wildcard TLS (`certificate-internal.yaml`: `athanor.local`, `*.athanor.local`) already cover `grafana.athanor.local` — zero Blocky/cert changes.
- S7 (server block evidence): `helm-release.yaml` has no `server` block in `grafana.ini` — missing `domain = grafana.athanor.local` + `root_url`. Redirects + screenshots affected.
- S8 (storage verdict, skill `storage` + guide §5.7): Q0 not-stateless (sqlite canonical: users/sessions/prefs) → Q1 not-CNPG (ADR-079 applies) → Q2 not-shared/reconstructible/media → leaf `longhorn-strict-local`, 1 PVC, precedent headscale `5Gi` (`apps/headscale/base/headscale-server.yaml:10-14`), `helm.sh/resource-policy: keep`, backup paired (Longhorn daily snapshot `0 3 * * *` retain 7 + weekly S3 `0 4 * * 0` retain 4 per-app group in `longhorn-system`; Velero file offsite is offsite SSOT; Barman N/A). Ephemeral rejected (violates Q2b + ADR-079 §2).
- S9 (CNP gap evidence): `base/networking/cnp.yaml` egress opens only DNS + `:8428` + `world :443`, but values provision VictoriaLogs (`:9428`) + VictoriaTraces (`:10428`) datasources — blocked under default-deny. No ServiceMonitor/PodMonitor/VMServiceScrape in dir while CNP opens `vmagent` ingress on `:80` — dead lane or external scrape, verdict required.
- S10 (history, read-only): `odd/tasks/grafana-adoption.md` (merged), `grafana-backbone.md` (merged), `grafana-admin-secret.md` (merged), `grafana-token-followup.md` (landed). `git log -- apps/observability/grafana/` on base shows `194f86f8`, `280ed69a`, `92dd5c1e`, `53f74b46`. Portfolio-site has zero grafana refs (`rg -i "grafana|screenshot" apps/portfolio-site/` empty) — screenshots pipeline is greenfield.

## Tasks

- [x] T1 (S1,S6,S7 — inline): route → `grafana.athanor.local` + `server` block (`domain`, `root_url=https://grafana.athanor.local`) in `grafana.ini`. Checks: `kustomize build` base+prod, kubeconform, `scripts/check-adr.sh`. → commit `e4033bdd`
- [ ] T2 (S3,S8 — inline, storage gates): PVC `longhorn-strict-local` 5Gi (precedente headscale) + `keep` + backup lanes + ADR-098 gates with evidence pasted (resource-set diff, `keep` audit, ownership map, pre-window proof; watch first reconcile). Lane: k3d-local-dev. Skills: `storage`, `workload-decision-review` Q0–Q2.
- [ ] T3 (S9 — inline): CNP egress lanes VL `:9428` + VT `:10428` + scrape verdict (add object or close lane with reason). Checks: `cilium-dbg preflight validate-cnp`, connectivity test in k3d. Skill: `design-cilium-policy`.
- [ ] T4 (S2 — inline): datasource verdict Jaeger vs Tempo (explicit close criterion) + confirm backend `grafana:80` vs `helm template` of pin 13.2.7 + reconcile chart/image skew. Checks: datasource live green.
- [ ] T5 (S1,S10 — inline): deterministic screenshot pipeline (which dashboards: VM seed, llm-usage, slo-portfolio-site; port-forward vs LAN URL; asset path in portfolio-site). Checks: reproducible screenshots.
- [ ] T6 (S1 — post-merge only): live verify `https://grafana.athanor.local` — `dig`, `curl -H "Host: grafana.athanor.local"`, Gateway, cert, pods Running, ESO `Ready=True`/`SecretSynced`, VMUser green. Record evidence per check.
- [x] T0 (S4,S5 — coordinator): worktree `~/workspaces/homelab.refine-grafana-polish` via `wt switch -c refine/grafana-polish --base forgejo/main` (private: new branch, never pushed — update-strategy rule 4). This doc + Engram mirror committed as C0.

## Skills (load SKILL.md fully before writing)

- `.agents/skills/storage/SKILL.md` + `docs/guides/storage-management.md` + `docs/conventions/storage-pvc-lifecycle.md` + `docs/conventions/longhorn-recurring-jobs.md`
- `.agents/skills/workload-decision-review/SKILL.md`, `.agents/skills/design-cilium-policy/SKILL.md`, `.agents/skills/k3d-local-dev/SKILL.md`
- `.agents/skills/secret-contract-proposal/SKILL.md` (if `secrets/contract.yaml` is touched: proposal only, never direct write), `.agents/skills/worktrunk-tea-flow/SKILL.md` (close-out), registry `.atl/skill-registry.md`

## Log

- L5 (2026-10-30, T1 `e4033bdd`): route hostname `grafana.homelab.local` → `grafana.athanor.local` (route-http.yaml:13) + `grafana.ini.server` block (domain + root_url=https://grafana.athanor.local) in helm-release.yaml. Evidence: kustomize build base+prod OK (hostnames + server block present in render); `scripts/validate-kubeconform.sh` PASS 20/20 (4 overlays); `scripts/check-adr.sh` FAIL pre-existing on base (NNN 103 duplicate: 103-cnpg-class-governance-backup-ownership vs 103-lb-only-external-services) — reproduced with changes stashed, not caused by T1; flagged to user for a separate fix.
- L1 (user 2026-10-30, verbatim): "grafana necesita un ODD de refine y terminar de integrarlo. Su HTTPRoute tiene 'homelab.local' e.g. Asi que tira un explore thoroughly y planeemos el ODD. Ya que necesito empezar a sacar screenshots de grafana UI para mi portfolio-site y tener https://grafana.athanor.local reachable everyday"
- L2 (user 2026-10-30, verbatim scope+storage): S2 + S3 above; coordinator loaded `storage` skill + guide §5.1–§5.8 + registry mid-session (late — harness lesson: load `.atl/skill-registry.md` at explore start for storage-shaped asks).
- L3 (user 2026-10-30, verbatim): S4 above. Coordinator delivered execution prompt; user corrected (S5): worktree + doc commit belong to this session. C0 covers T0 only.
- L4 (2026-10-30, C0 `6ca5e42d`): worktree created from `forgejo/main@90191488`; this doc written; Engram mirror `odd/grafana-polish/tasks` saved; committed clean on `refine/grafana-polish`. T1–T6 await fresh-session execution.
