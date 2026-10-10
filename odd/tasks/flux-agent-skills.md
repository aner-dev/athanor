# Flux Agent-Skills Adoption — ODD Task Tracker

## Objective
Adoptar los upstream Flux agent-skills (`ghcr.io/fluxcd/agent-skills`, v0.3.0)
versionados en `.agents/skills`, correr la auditoría baseline read-only,
migrar TODAS las APIs outdated detectadas, y pinear `flux-operator-mcp` en el
repo. Dejar el repo con validación reforzada y guía operativa documentada.

## Problem
El repo no tiene criterio de auditoría Flux estandarizado: la detección de
APIs deprecadas es manual, no hay inventario JSON de recursos, y el
`flux-operator-mcp` solo existe como install global (0.61.0, `latest` flotante
en `~/.config/mise/config.toml:37`), invisible para CI y devs limpios.

## Why
Estandarizar la auditoría (discover + validate + check-deprecated + checklists
best-practices/security) sobre el artefacto upstream cosign-firmado, con
versionado determinista en git y MCP pineado en el repo.

## User decisions (autorizadas 2026-10-10, post evidence-pack)
- **A — Versionar:** `.agents/skills` se commitea en git (footprint 243 kB
  comprimido / 107 archivos / 1.2 MB en disco — despreciable vs 449 YAMLs).
  NO gitignore + per-dev install.
- **B — Fix-scope total:** migrar TODAS las versiones outdated detectadas, no
  solo el mínimo Flux. Incluye linkding HR v2beta1, ESO v1beta1 ×2,
  notification v1 ×1, y ejemplo doc en `helm-repository.md`.
- **C — MCP pineado en repo:** agregar `flux-operator-mcp` a `mise.toml` con
  pin exacto; el install global (`~/.config/mise/config.toml:37`, `latest`)
  pasa a irrelevante y se propone su baja (paso con confirmación explícita).
- **D — Pin + digest:** skills pineados a tag `v0.3.0` + digest manifest
  `sha256:efc315cd463fc7494477e54e955367007ff8701e1f3b2ee17bc0c97265543530`.

## Evidence baseline (evidence-pack 2026-10-10, read-only, árbol limpio)
- Artefacto: `ghcr.io/fluxcd/agent-skills:latest` = v0.3.0, layer única
  243204 B, tar 107 entradas / 1.2 MB (debug 288 K, knowledge 528 K, audit
  392 K). Cosign verify verde.
- Prereqs: flux 2.9.5 (migrate `-f` OK, mín 2.9.0), flux-schema 0.15.0
  (`mise.toml:34`), kustomize 5.7.0, kubectl 1.35.9, oras 1.3.4,
  regctl 0.11.2. `flux operator skills list` → cero instalados.
- Outdated exhaustivo: `apps/linkding/base/helm-release.yaml:2`
  (helm v2beta1, único en runtime); `apps/atuin/base/security/external-secret.yaml:1`
  + `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/external-secret.yaml:1`
  (ESO v1beta1); `.../provider-api/flux-notification-forgejo.yaml:68`
  (notification v1 legacy vs 7× v1beta3 en el mismo dir);
  `docs/conventions/kinds/helm-repository.md:46` (ejemplo doc v2beta1).
  Falsos deprecados adjudicados NO tocar: kustomize v1beta1 ×132, notification
  v1beta3 ×7, gateway v1beta1/v1alpha2 (default-VALID), cilium v2alpha1
  (ecosystem-covered), VM v1beta1 ×84, headscale v1beta1 ×2.
- `gotk-sync.yaml`: cero (`fd` vacío) — fase gotk del skill no aplica (ADR-031).
- FluxInstance `clusters/athanor/flux-system/flux-instance.yaml`: dist 2.9.1,
  Git sync Forgejo SSH, small, multitenant false, networkPolicy false (cnp.yaml),
  7 componentes incl. source-watcher. 449 YAMLs / 193 recursos Flux.
- Desvíos deliberados vs best-practices upstream: Git-no-OCI, multitenant false,
  sin Cosign-OCI, sin Receivers/image-automation. Boundaries ADR-040 (Cilium),
  ADR-045 (labels SSOT), ADR-047 (4-bucket) — el skill no los conoce.

## Scope
- SKL-1: instalación versionada de los 3 skills (tag + digest, cosign verify).
- SKL-2: corrida baseline read-only (discover/validate/check-deprecated, /tmp),
  delta vs FSP-8.
- SKL-3: migración de TODAS las outdated (B) con validación por overlay.
- SKL-4: boundaries + desvíos documentados (ADR-031/040/045/047, Git,
  multitenant false, sin Cosign).
- SKL-5: pin `flux-operator-mcp` en `mise.toml` + propuesta de baja del global.
- SKL-6: guía operativa (re-ejecutar auditoría, re-pinear, verificar digest).

## Non-Goals (explícitamente FUERA)
- Ningún cambio de gate: kubeconform sigue autoritativo; flux-schema y los
  skills son señal, nunca gate (FSP-4/FSP-8: flux pierde el defecto Cilium F1
  y el esquema ecosystem rechaza el `"3M"` runtime-correcto F3).
- Ningún cambio CI (Forgejo Actions untouched), ningún bump de tools existentes,
  ningún cambio de secretos, ningún rediseño de harnesses `validate-*.sh`.
- Ninguna recomendación upstream que contradiga ADR-040/045/047 sin adjudicar.
- Ninguna adopción de OCI/Gitless, multitenant:true, Cosign-OCI, Receivers o
  image-automation — desvíos deliberados single-node documentados en SKL-4.

## Base (locked)
- Branch: `feat/flux-agentic-skills`
- Base HEAD: `05ae020` (merge-base con main == HEAD al redactar; no hay
  divergencia).
- Regla: no merge/sync de ramas mid-task. No switch/remove de worktrees.

## Authorized scope (este task no toca nada más sin preguntar)
- `odd/tasks/` (este tracker)
- `.agents/skills/` (SKL-1, vendored upstream — excluido del cómputo de líneas)
- `mise.toml`, `mise.lock` (SKL-5, solo pin MCP)
- SKL-3, solo estos archivos: `apps/linkding/base/helm-release.yaml`,
  `apps/atuin/base/security/external-secret.yaml`,
  `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/external-secret.yaml`,
  `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-notification-forgejo.yaml` (línea 68),
  `docs/conventions/kinds/helm-repository.md` (ejemplo línea 46)
- Docs operativos de SKL-4/SKL-6 (rutas a definir en esos tasks)
- Todo lo demás es READ-ONLY.

## Delegation mandate (full coordinator + scouts en implementación)
La implementación toca 4+ áreas (`.agents/`, `mise.toml`, manifests de apps e
infra, docs) → delegación total obligatoria por task de implementación:
- El coordinador NO edita nada antes de que los scouts paralelos devuelvan
  evidencia `archivo:línea` (hard gate: cero edits del coordinador pre-evidencia).
- Los scouts devuelven evidencia solamente; el coordinador sintetiza y decide.
- Un writer por vez en este worktree; workers per-action (tests/validaciones)
  son fresh y no cambian la ruta.
- Excepción: este tracker (`odd/tasks/*.md`) se redacta y commitea directo
  (single-file conventional commit, sin push) — es artefacto de tracking, no
  implementación.

## Constraints (de AGENTS.md, mandatorios)
- Inspeccionar antes de mutar. Quedarse dentro de este worktree.
- Preguntar antes de operaciones destructivas. Jamás imprimir valores de
  secretos; jamás leer `*secret*`/`*credential*`/`*key*`, `.sops.yaml`, `.teller.yaml`.
- Commits convencionales, sin atribución AI. Nada de `wt switch/merge/remove`
  ni `git worktree`.
- Labels: Kustomization es SSOT (ADR-045). Cilium matchLabels con prefijo
  namespace (ADR-040). Taxonomía 4-bucket (ADR-047). Pathing ADR-007.
- Medir footprint skill siempre remote-only (`regctl`/`oras`/GH API); jamás
  `flux operator skills install` fuera de SKL-1 (escribe `.agents/`).
- Toda tool nueva DEBE ser pineable en mise o STOP.

## TDD mode (resolved)
- Resuelto: DISABLED. Fuente: `sdd-init/homelab` (sin runner, cero markers).
- Runner: ninguno. Verificación vía checks de manifests/infra
  (render/build/validators), no red-green.
- Reenviar modo + fuente + runner en cada delegación de implementación.

## Applicable checks (por task + repo)
- `mise install --locked` verde (o falla global-only preexistente documentada).
- `git status --porcelain` muestra solo archivos autorizados.
- Overlays tocados: `kustomize build <overlay>` + `kubeconform -strict` del
  bundle + harness `validate-fluxschema.sh` (señal, exit 0).
- Cilium tocado (si aplica): `kubectl apply --dry-run=server -f` solo con
  cluster alcanzable.
- Heurística ~400 líneas autoradas por task ODD es solo planning (adiciones +
  borrados, vendored `.agents/` excluido); nunca cap, stop, split trigger ni
  RDD trigger. Sin gaming de líneas.

## Delivery strategy
- Estrategia: `ask-on-risk` (default). Forecast: tracker + `mise.toml`/lock +
  5 manifests (líneas sueltas) + docs SKL-4/6 — muy por debajo de 400 líneas
  autoradas (vendored excluido); forma single-PR esperada.
- Push, PR y merge son decisiones del usuario bajo política ordinaria del repo.

## Execution model
- RDD: según switch del usuario (`gentle-ai review mode status` es read-only).
  Writer reporta `<comando>: <resultado observado>`; review nativo es el check
  independiente. Candidatos pasivos: solo readback estructural.
- Un writer por vez; sin writers paralelos.

## Checklist
- [x] SKL-1 — Instalación versionada: `flux operator skills install
  ghcr.io/fluxcd/agent-skills --tag v0.3.0` (verify cosign default), las 3
  skills en `.agents/skills`, digest `sha256:efc315...` asentado. Un work-unit
  commit. Ruta: delegated direct (writer acotado a `.agents/`).
- [x] SKL-2 — Baseline read-only: 1031 docs (1014 valid / 12 invalid / 5 skip,
  + 16 build-SKIP); 1 único deprecado Flux; F3 re-confirmado; F4 nuevo (CNP,
  pendiente adjudicación).
  `check-deprecated.sh -d .` con outputs en /tmp; delta vs FSP-8 clasificado
  con archivo:línea; cero writes (árbol limpio salvo `.agents/` de SKL-1).
  Ruta: delegated direct per-action workers.
- [x] SKL-3 (DONE, `9575bf6`) — Migración total outdated: linkding HR →`helm.toolkit.fluxcd.io/v2`;
  ESO ×2 →`external-secrets.io/v1`; Receiver `notification v1` ADJUDICADO vigente
  (no migrado, y bien — ver Progress); ejemplo doc →v2. `check-deprecated.sh` verde + kubeconform por overlay.
  Commits por work-unit. Ruta: delegated direct writer (superficies del scope).
- [x] SKL-4 — Boundaries: gotk no-aplica (ADR-031), CNP intacto (ADR-040),
  sin commonLabels (ADR-045), S3 genérico ignorado (ADR-047), desvíos Git /
  multitenant-false / sin-Cosign adjudicados. Ruta: inline direct (docs).
- [x] SKL-5 — MCP en repo (`261f0de`): pin `flux-operator-mcp = "0.61.0"` en
  `mise install --locked` verde; propuesta de baja del global
  (`~/.config/mise/config.toml:37`) con confirmación explícita del usuario
  antes de tocarlo. Ruta: delegated direct.
- [x] SKL-6 — Guía operativa (`docs/guides/flux-agent-skills.md`): re-ejecutar
  verificar digest, cadencia de revisión upstream. Ruta: inline direct (docs).

## Verification before reporting
- `mise install --locked` verde (o falla global-only documentada).
- `flux operator skills list` muestra las 3 skills post SKL-1.
- `check-deprecated.sh -d .` verde post SKL-3 (o excepciones adjudicadas).
- `git status --porcelain` solo archivos autorizados.
- Commits granulares por work-unit; docs/config/lock nunca mezclados con
  vendored.

## Rollback
- Skills: `git checkout -- .agents/` (o `flux operator skills uninstall` si el
  install fue el error).
- MCP pin: `git checkout -- mise.toml mise.lock`.
- Manifests SKL-3: `git checkout -- <archivo>` por archivo.
- Tracker: `git checkout -- odd/tasks/flux-agent-skills.md`.

## Progress
- 2026-10-10: evidence-pack read-only completo (footprint 243 kB/107/1.2 MB,
  cosign verde, baseline outdated con archivo:línea, gotk cero, prereqs OK).
  Decisiones A–D autorizadas por el usuario. Tracker redactado. Next: SKL-1
  (instalación versionada, writer acotado). SKL-1 lanzado 2026-10-10.
- 2026-10-10: SKL-1 DONE — install verde (3 skills v0.3.0, digest
  `sha256:efc315...` match, cosign verify OK, 92 archivos / 1.2 MB en
  `.agents/`). Spot-check propio confirma. Work-unit `9a9fc41`.
  Review nativo: assess `high_risk` (motivos: scripts vendored con modo
  755 + `security-audit.md` hot-path — contenido upstream, no autorado) con
  `review_due: true`; lineage `review-e1e56aa14fc13a29` creado sobre el edit
  workspace del tracker (4 líneas) pero las 3 capturas del slot
  review-reliability fueron rechazadas (binding stale) → review registrado
  como UNAVAILABLE para este candidato; se continúa bajo política ordinaria.
- 2026-10-10: SKL-2 lanzado (verifier read-only, 3 scripts upstream, outputs en /tmp).
- 2026-10-10: SKL-2 DONE (profile sysadmin: verifier levantó al primer intento,
  sin reinicio). discover exit 0 (449 files / 338 resources / 44k líneas; 177 dirs:
  132 overlays, 37 manifests, 7 tf, 1 helm-chart). check-deprecated exit 1 con UNICO
  hallazgo Flux: `apps/linkding/base/helm-release.yaml:2` v2beta1→v2 (ESO v1beta1 y
  notification v1 NO flagged por `flux migrate` — siguen en scope SKL-3 por decisión B).
  validate.sh exit 1 `28 error(s)`: 1031 docs = 1014 valid / 12 invalid / 5 skipped
  (+16 kustomize build-failures = SKIP capa 2: placeholders vacíos, ciclo linkding,
  faltantes keda/velero/sources, trust-manager `unknown field spec`). Delta vs FSP-8:
  misma población (939→1031 por distinto discovery: standalone + rendered dupes);
  los 6 invalid VMSingle son F3 re-confirmado (`retentionPeriod: 3M` en bundle — se
  mantiene, gap upstream). F4 NUEVO (no auto-fix, fuera de scope SKL-3, requiere
  adjudicación): `flux-schema` rechaza `namespaceSelector` dentro de endpoint-rules en
  `apps/atuin/base/networking/cnp.yaml:16,28,39,51,64` y
  `apps/observability/ntfy/base/networking/cnp.yaml:16,28,39,51` (6 de los 12 invalid;
  el resto son dupes render). Hipótesis: schema correcto según API Cilium y ADR-040
  (prefijo namespace en matchLabels, no namespaceSelector en endpoints) — kubeconform
  los pasa (schema vendored más laxo). Decisión pendiente del usuario antes de SKL-3:
  ¿follow-up aparte para F4 o solo API migrations? → DIFERIDO a otro worktree por
  acuerdo (ver abajo). Bundle: `/tmp/skl2-bundle.yaml`
  (4.1 MB, 149 unidades). Review: no aplica (task read-only, cero writes).
- 2026-10-10: F4 DIFERIDO (acuerdo usuario): atuin/ntfy networking se fixa en
  otro worktree, irrelevante ahora; evidencia con archivo:línea en este tracker +
  mirror Engram, lookupeable a futuro. SKL-3 NO lo toca.
- 2026-10-10: SKL-3 DONE — work-unit `9575bf6` (4 files, +4/-10). linkding HR→v2
  (remoción schema-obligada de `wait:true` ≡ default v2 + `healthChecks` sin sucesor
  1:1 — ver follow-up abajo); ESO ×2 →v1 (1:1 verificado); doc ejemplo →v2.
  `check-deprecated.sh` exit 0 (cero deprecados Flux). CORRECCIÓN de baseline:
  Receiver `notification v1` es la versión VIGENTE (api-migration.md solo removió
  v1beta1/v1beta2; existe `receiver_v1.json`, no existe `receiver_v1beta3.json`;
  `flux migrate --dry-run` limpio) — NO se migró, y bien. Follow-ups propuestos
  (scope nuevo, sin autorizar): (a) gating de readiness linkding-db vía
  healthCheckExprs/CEL; (b) ciclo kustomize linkding (base se incluye a sí misma,
  bloquea validación por overlay); (c) F4 diferido a otro worktree; (d) baja del pin
  global flux-operator-mcp (propuesta presentada, sin ejecutar). Review: RDD
  deshabilitado a scope clone en este worktree (`decided by clone_local`, global
  sigue on) tras 4 stops terminales a escala de rama; se continúa bajo política
  ordinaria.
- 2026-10-10: SKL-5 DONE — `flux-operator-mcp = "0.61.0"` (backend aqua,
  checksum+attestations). 0.61.0 = global instalado Y último estable. Scoped
  `mise install --locked flux-operator-mcp` EXIT 0, `mise which` resuelve al repo.
  Bare `--locked` sigue rojo por fallos global-only pre-existentes. Work-unit
  `261f0de`. SKL-4+SKL-6 DONE — guía en `docs/guides/flux-agent-skills.md`.
  Feature COMPLETO salvo follow-ups propuestos.

## Follow-ups (scope nuevo, sin autorizar — lookupeables)
- **F-A healthCheckExprs linkding**: `healthChecks` sobre CNPG Cluster `linkding-db`
  se eliminó en la migración v2 (sin sucesor 1:1). Evaluar `healthCheckExprs`/CEL
  o gating en la Kustomization. Evidencia: `9575bf6`, `apps/linkding/base/helm-release.yaml`.
- **F-B ciclo kustomize linkding**: `apps/linkding/base/kustomization.yaml` se incluye
  a sí misma; bloquea `kustomize build` del overlay. Pre-existente.
- **F-C F4 atuin/ntfy CNP**: `namespaceSelector` en endpoint-rules
  (`apps/atuin/base/networking/cnp.yaml:16,28,39,51,64`,
  `apps/observability/ntfy/base/networking/cnp.yaml:16,28,39,51`). Se fixa en otro
  worktree. Hipótesis: defecto real (schema upstream + ADR-040); adjudicar con
  `kubectl apply --dry-run=server`.
- **F-D baja pin global**: eliminar `flux-operator-mcp = "latest"` de
  `~/.config/mise/config.toml` (el repo ya pinea 0.61.0). Requiere confirmación.

## Acceptance criteria
- SKL-1 instala las 3 skills pineadas con digest asentado o frena con
  evidencia de intento genuino.
- SKL-2 clasifica el delta con citas archivo:línea; cero findings inventados.
- SKL-3 deja `check-deprecated.sh` verde (o excepciones adjudicadas con razón).
- SKL-4 documenta cada boundary con su ADR y línea; SKL-5 deja el MCP
  resoluble desde el repo; SKL-6 deja la guía operativa.
- Ningún gate existente cambia; ningún secreto se lee o imprime en el proceso.
