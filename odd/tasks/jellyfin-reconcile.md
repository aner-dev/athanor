# Jellyfin reconcile against current main — fresh slice (lane B)

Lane B per human decision 2026-11-29: the Nov-19 lane
(`feat/jellyfin-declarative-setup`, 7 commits, 1659 behind `forgejo/main`)
is closed as superseded-stale — main has since merged `feat/jellyfin-sso`
(#831: SSO plugin seed + fixes T2d–T2i), resource sizing, and both contract
payloads. This slice re-validates declarative provisioning (seed XML +
reconcile Job) against the current tree. Zero UI clicks. Pre-merge only:
no live-cluster touch (single-writer rule); disposable validation lane only.

## Specs
- S1: "dale con B, ejecuta de punta a putna, todo"
- S2: "si, arranquemos por jellyfin, de punta a punta"
- S3: declarative provisioning (seed `system.xml` + `jellyfin-reconcile`
  Job/CronJob) holds against current main post-SSO; README matches the tree
- S4: "ejecutalo de punta a punta" — validación: L2+L3 local + shellcheck
  del script + lane descartable solo jellyfin+Job (podman precedent: k3d
  rootless bloqueado por cgroup delegation); alternativa registrada: Job
  idempotente read-then-write permite validar post-merge en live

## Tasks
- T1 (S1,S2): feature doc + worktree `feat/jellyfin-reconcile` off
  `forgejo/main` — route: track, commit #1
- T2 (S3): README refresh — 4 stale blocks (`:91-100` hand-Secret,
  `:151-160` aggregator, `:173` contract pending, `:179-180` no-security/)
  — route: implement, commit
- T3 (S4): L2/L3 local (kustomize build, kubeconform, values-subset,
  label-taxonomy, namespaces, doc-links) + shellcheck del script —
  route: verify, commit fixes
- T4 (S4): lane descartable jellyfin+Job vs pinned real server
  (`jellyfin/jellyfin:2026111613`), rerun idempotente con cero POSTs
  mutantes — route: verify, commit fixes
- T5 (S1): closeout — commits en units, reporte PR-ready, retiro worktree
  lane vieja — route: track
- T6 (S4): lane evidence registrado en L6 — route: verify

## Log
- L1 (user, verbatim 2026-11-29): "Todavía no me parece que hayamos terminado
  el trabajo con Jellifin ya que toda esa data de UI, username, etc me
  gustaría configurarla todo through GitUps y YAML o Config Files."
  (lineage: `odd/tasks/jellyfin-provisioning.md` L1; el intent no cambió,
  la base sí)
- L2 (user, verbatim 2026-11-29): "si, arranquemos por jellyfin, de punta
  a punta"
- L3 (user, verbatim 2026-11-29): "dale con B, ejecuta de punta a putna,
  todo" (typo `putna` sic)
- L4 (2026-11-29): lane vieja medida: 7 commits propios, 1659 behind,
  conflictos candidatos `apps/media/jellyfin/README.md` (+121/-32 en main)
  y `contracts/contract.yaml` (entradas ajenas: backup/ente/miniflux/
  navidrome). Decisión humana: B (slice fresco, no rebase).
  `check-base-integrity.sh --all` PASS en el worktree nuevo.
- L5 (2026-11-29): survey post-SSO (explorer): imagen
  `jellyfin/jellyfin:2026111613` digest `sha256:e9351b73…03f81c`
  (`helm-release.yaml:230-232`); seed SSO `seed-sso-plugin` + `sso-auth.xml`
  + zip b64 one-line presentes; script 539 líneas, 12 funciones, sin
  ítems SSO en desired state; CronJob `suspend:true`, Secret
  `jellyfin-admin` `optional:true`; contrato admin+secrets presente,
  sin entrada en allowlist; L6 `live-extra admin_username` RESUELTO 2026-11-29
  con token humano: campo huérfano borrado (`put -cas=7` sin el campo;
  recomendación cumplida: borrar, no adoptar). `bao:audit --live` (root)
  0 errores, 0 líneas jellyfin; 3 WARN restantes ajenos (adopt-alias
  cloudflare/qbittorrent). Valores nunca impresos.
- L6 (2026-11-29): lane podman vs imagen pineada
  `jellyfin/jellyfin:2026111613` (child amd64 verificado
  `10ee6bac…f97b39c2fb479a916` = `helm-release.yaml:228`). Run A sin dirs:
  400 en ambas shapes + hint nuevo que nombra el path faltante y la
  precondición, EXIT=1 (decisión humana, no silencio). Run B con dirs:
  EXIT=0 — admin reusado, 3 librerías vía shape `libraryOptions` (API
  actual confirmada en 13.0.0, sin fallback), API key creada, system
  aplicadas 3 keys, policy/prefs in sync. Run C rerun: EXIT=0, todo
  in sync, solo auth POST. Dry-run sobre convergido: 0 would-POSTs,
  EXIT=0. Teardown lane-owned, password de prueba shreddeado.
- L7 (2026-11-29): push `forgejo feat/jellyfin-reconcile` + PR #1110.
  Vieja lane `feat/jellyfin-declarative-setup` queda en su worktree sin
  tocar (sus 7 commits son evidencia hasta que este slice mergee).
  (recomendación: borrar huérfano, no adoptar — Job usa `ADMIN_USER=admin`
  hardcodeado; borrado pendiente de token explícito humano).
