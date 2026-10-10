# Flux Agent-Skills — Guía operativa

## Qué hay instalado

- **Skills upstream** `ghcr.io/fluxcd/agent-skills` **v0.3.0**, versionados en
  `.agents/skills/` (digest manifest
  `sha256:efc315cd463fc7494477e54e955367007ff8701e1f3b2ee17bc0c97265543530`,
  firma cosign verificada al instalar). 3 skills: `gitops-knowledge`,
  `gitops-repo-audit`, `gitops-cluster-debug`.
- **MCP** `flux-operator-mcp = "0.61.0"` pineado en `mise.toml` (era solo global).
  Propuesta pendiente: dar de baja `flux-operator-mcp = "latest"` de
  `~/.config/mise/config.toml` (el repo ya es la única fuente necesaria).

## Boundaries (qué no hacen los skills acá)

- **kubeconform sigue siendo el gate.** Los skills y flux-schema son señal,
  nunca gate: flux-schema pierde defectos reales de Cilium (F1, probado en
  FSP-4) y su esquema ecosystem rechaza el `retentionPeriod: "3M"`
  runtime-correcto (F3 — se mantiene `"3M"`, gap upstream).
- **ADR-040 (Cilium):** las recomendaciones genéricas de networkPolicy del
  skill no aplican; rige matchLabels con prefijo namespace.
- **ADR-045 (labels):** nada de `commonLabels` en HelmReleases; todo label
  global vía `kustomization.yaml`.
- **ADR-047 (buckets):** ignorar recomendaciones S3 genéricas; rige la
  taxonomía de 4 buckets.
- **ADR-031:** la fase del skill que busca `gotk-sync.yaml` siempre da
  negativo acá (migración a FluxInstance completa).
- **Desvíos deliberados** vs best-practices upstream: sync Git (Forgejo SSH,
  no OCI/Gitless), `multitenant: false` (single-node), sin Cosign-OCI, sin
  Receivers ni image-automation.
- **F4 diferido:** `namespaceSelector` en endpoint-rules de
  `apps/atuin/base/networking/cnp.yaml` y
  `apps/observability/ntfy/base/networking/cnp.yaml` se fixa en otro worktree.
- **Receiver `notification.toolkit.fluxcd.io/v1` es vigente** (no migrar a beta).

## Re-ejecutar la auditoría

```bash
.agents/skills/gitops-repo-audit/scripts/discover.sh -d . > /tmp/discover.json
.agents/skills/gitops-repo-audit/scripts/validate.sh -d . -c .fluxschema.yml -b /tmp/bundle.yaml
.agents/skills/gitops-repo-audit/scripts/check-deprecated.sh -d .
```

Bundles siempre en `/tmp`, nunca en el repo. `check-deprecated` usa
`flux migrate -f . --dry-run` (requiere flux ≥ 2.9.0); exit 1 = encontró
deprecados (es señal esperada, no falla del task). Solo cubre APIs Flux —
ESO y notification se validan contra `schemas/` + kubeconform.

## Re-pinear / verificar

```bash
regctl manifest get ghcr.io/fluxcd/agent-skills:<tag>   # digest esperado
flux operator skills list                                # 3 skills, tag, digest
flux operator skills install ghcr.io/fluxcd/agent-skills --tag <vX>  # nunca --verify=false
```

Tracker del trabajo: `odd/tasks/flux-agent-skills.md`.
