# weather-proxy (ADR-161, app-BFF decision (a))

Internal-only weather BFF: `https://weather.athanor.local` → Open-Meteo
(primary) + MET Norway (secondary) for Breezy `freenet`.

Status: image digest pending operator push (see tracker L3). Until pinned,
this base renders but must not activate.

- Runtime: first-party `src/weather-bff` (stdlib-only Python, no deps),
  1 replica `Recreate`, real `httpGet /healthz` probes.
- Cache: `emptyDir` `/cache` (reconstructible, no PVC, no backup).
- Egress: ADR-122 form 1 only — `toEndpoints gost.media:8888` + `HTTPS_PROXY`
  env (gag values, no secrets). No `toFQDNs`.
- Ingress: Gateway-only (`cilium-envoy` lane); Cilium#49297 workaround
  retired (no ExtAuth filter on this route — re-add only with evidence).
- No `/metrics` → NO scrape (declared absence). No secrets (no ESO/SOPS).
- No ExternalAuth: Breezy/DAVx5-class native clients (radicale precedent).
- Activation: NOT ADOPTED — no `apps/kustomization.yaml` line in this
  slice. Topology is declared there, never inferred.
