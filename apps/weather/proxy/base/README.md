# weather-proxy (ADR-161)

Internal-only weather BFF: `https://weather.athanor.local` → Open-Meteo
(primary) + MET Norway (secondary) for Breezy `freenet`.

Status: scaffolding. `/forecast`, `/air-quality`, `/geocoding`, `/yr`
answer `501` until `S-connect-gap` is decided (nginx cannot originate
HTTPS through gost `CONNECT`; lane decides tiny app BFF vs form-2
amendment). No live 200 claimed.

- Chart: bjw-s `app-template` (shared OCI pin), 1 replica `Recreate`.
- Cache: `emptyDir` `/var/cache/nginx` (reconstructible, no PVC, no backup).
- Egress: ADR-122 form 1 only — `toEndpoints gost.media:8888`. No `toFQDNs`.
- No `/metrics` → NO scrape (declared absence). No secrets (no ESO/SOPS).
- Probes: `tcpSocket :8080` (no `httpGet` theater on 501 stubs).
- Activation: NOT adopted — no `apps/kustomization.yaml` line in this
  slice. Topology is declared there, never inferred.
