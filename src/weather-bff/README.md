# weather-bff — operator README (L0)

Internal-only BFF for public weather APIs (ADR-161). Serves Breezy freenet:
`GET /forecast /air-quality /geocoding /yr`, `GET /healthz`.

- Upstream: Open-Meteo (forecast, air-quality, geocoding) + MET Norway (yr).
  Egress rides `HTTPS_PROXY` (gost :8888, ADR-122 form 1). No direct world.
- Params are allowlisted per endpoint; coords rounded to 4 decimals.
- Cache: `CACHE_DIR` disk (emptyDir in-cluster, reconstructible, no backup).
  TTLs: forecast 600s, air-quality 1800s, geocoding 86400s, yr 600s.
- Identity: `User-Agent: athanor-weather-bff/1.0`; responses carry
  `X-Data-Source` attribution (CC BY 4.0 / NLOD 2.0) + `X-Weather-Cache`.
- Resources: Nano tier (50m/64Mi req). No `/metrics` — declared absence.
- No homepage widget (machine API, no UI).
- No secrets in code or image. `HTTPS_PROXY`/`NO_PROXY` come from the
  HelmRelease env (gag values, no credentials).

Run: `PORT=8080 CACHE_DIR=/tmp/wcache python3 app.py`
Test: `python3 -m unittest -v`
