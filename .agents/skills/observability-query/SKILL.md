---
name: observability-query
description: "Trigger: query metrics/logs/traces/alerts in repo dialect, MetricsQL/LogsQL help, check what is firing, discover labels/fields. Curl-based querying of vmsingle/VictoriaLogs/VictoriaTraces/Alertmanager through house endpoints and CNP-safe paths. Adapted from upstream VictoriaMetrics/skills query plugin (attribution inside); house-authored parts are endpoints, auth, and lanes only."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "0.1-draft"
---

# Observability Query — DRAFT SCAFFOLD

> Status: scaffold only. The fresh execution session authors this skill per
> `odd/tasks/observability-audit-skill.md` (T1+T3). Do not treat this file
> as the skill until the DRAFT banner is removed.

## Intended shape (adapted, not reinvented)

Follow upstream `VictoriaMetrics/skills` query plugin
(`victoriametrics-query`, `victorialogs-query`, `victoriatraces-query`,
`alertmanager-query` + `api-reference.md` pattern) with attribution.
MCP is 0-active in this environment: every check is curl-based.

## Intended hard rules (to confirm at authoring)

- Auth via curl config file (mode-0600, `VM_CURL_CONFIG`), never `-H` on
  the CLI, never printed values — same as upstream, matches house hygiene.
- Endpoints named in this skill must be proven live first (T1 inventory):
  no fictional URLs. Prefer ClusterIP + `kubectl port-forward` or
  documented CNP-safe paths; state which.
- Read-only: query skills never mutate (no silences without explicit order;
  alertmanager `alertmanager-query` upstream can manage silences — gate that
  behind explicit human authorization here).

## References to write

- `references/endpoints.md` — proven endpoints + how to reach them.
- `references/api-reference.md` — adapted query constructs (MetricsQL /
  LogsQL / traces / alerts) with house examples.
