# Provisioning one-shot (verified 2026-10-30)

Grafana 13 file provisioning reads
`/var/lib/grafana/dashboards/default` exactly ONCE per pod start.
Evidence: full pod logs contained a single
`provisioning.dashboard ... "starting to provision dashboards"` →
`"finished to provision dashboards"` pair (52ms, 4 datasources inserted,
0 dashboard inserts, 0 errors), with no 10s re-poll afterwards.

Failure shape: pod born 18:14:34 UTC, HelmRelease v10 succeeded 18:50:57 UTC
with Restart Count 0. ConfigMap updates synced into the running pod by kubelet
are never re-read — the 12+ file watcher does not fire on k8s
projected-volume sync (same class as grafana/grafana#115416). UI then shows
"create your first dashboard" while the files sit correctly mounted and
JSON-valid (all three verified Classic v1, schema 39, via
`cm/grafana-grafana-dashboards-default -o json` + python).

Rule: after ANY change to dashboard/datasource provisioning content, restart
the Deployment (`kubectl -n grafana rollout restart`) even when Flux reports
Ready — Ready means the Helm release reconciled, not that Grafana re-read the
files. Confirm with a fresh start→finish pair in logs + the UID listed in UI.

Related: datasource inserts DO log per-name at info
(`provisioning.datasources ... inserting datasource from configuration`);
dashboard inserts do not — absence of errors is not proof of load. Count the
runs, don't grep for inserts.

Format gate: file provisioning accepts Classic v1 JSON only. Exports from the
Grafana 13 GUI "Classic" option may still carry v2 schema
(grafana/grafana#123607, #126641) — never paste GUI exports blindly; the
repo's three dashboards are hand-kept v1 and must stay v1.
