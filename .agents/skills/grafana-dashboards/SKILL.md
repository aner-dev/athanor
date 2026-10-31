---
name: grafana-dashboards
description: "Trigger: grafana dashboard vacío, create your first dashboard, dashboard no aparece, provisionar dashboard, dashboard as code."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Grafana Dashboards (as-code, CLI only)

## Activation Contract

Use when Grafana shows empty state or a dashboard must be added/changed.
All writes go through git (`apps/observability/grafana/base/helm-release.yaml`);
never create or edit anything in the Grafana UI (sqlite is ephemeral,
`persistence.enabled: false` on main — UI edits die on restart).

## Hard Rules

- Vehicle only: `dashboards.default.<key>.json` + provider `default`
  (`/var/lib/grafana/dashboards/default`). No sidecar labels, no UI imports.
- Dashboard JSON must be Classic v1 (`title`, `uid`, `panels`,
  `schemaVersion`); Grafana 13 file provisioning rejects v2-resource exports
  (grafana/grafana#123607). Reference datasources by name via the
  `${datasource}` template variable — never invent a datasource UID.
- `uid` is mandatory, stable, filename-safe (kiosk URLs and screenshots key
  off it). Never print secret values; ESO/SOPS payloads are names only.

## Decision Gates

| Symptom | Action |
| --- | --- |
| Home shows "create your first dashboard" | Run triage in Execution Steps before touching git |
| Files mounted but UI empty | Check one-shot gap in `references/provisioning-one-shot.md`, then restart |
| New dashboard needed | Add key under `dashboards.default`, validate JSON, let Flux reconcile, then restart + confirm |
| Panels show "No data" | Query the signal in VMSingle first — missing series is a data gap, not a dashboard bug |

## Execution Steps

1. Confirm mounts: `kubectl -n grafana describe pod -l app.kubernetes.io/name=grafana | grep dashboards/default`.
2. Validate mounted JSON without secrets:
   `kubectl -n grafana get cm grafana-grafana-dashboards-default -o json | python3 -c "json.load per key; require title/uid/panels"`.
3. Compare provisioning runs vs pod age:
   `kubectl -n grafana logs deploy/grafana-grafana | grep -c "starting to provision dashboards"`.
   Count == 1 with an older pod + newer CM = one-shot gap → restart.
4. Fix: `kubectl -n grafana rollout restart deploy/grafana-grafana`, wait
   `rollout status`, confirm a new "starting to provision dashboards" pair.
5. User confirms the UID listed in the UI (API search needs auth — human side).

## Output Contract

Return: UIDs present/missing with evidence (mount lines, JSON validity,
provisioning-run count), restart performed or proposed, UI confirmation status.

## References

- `references/provisioning-one-shot.md` — the one-shot evidence, upstream issues, restart rule.
- Sibling triage skill `observability` (missing telemetry); vehicle snippets on
  unmerged `docs/grafana-provisioning-vehicle` appendix A until merged (link, never duplicate).
