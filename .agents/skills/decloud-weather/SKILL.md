---
name: decloud-weather
description: >
  Trigger: weather self-host, wttr.in, open-meteo, WWO key, weather proxy,
  no-telemetry weather. Owns the weather-surface WHAT: which upstream is
  served, keyless vs keyed, cache posture. HOW delegates to workload-decision-review.
license: Apache-2.0
---

# Decloud Weather

Scope: homelab only. No secret values. wttr.in has NO official image
(scout 2026-11-18: `icedream/wttr.in` 2016 amd64-only) + sample-config defects
(`weather.wwo.token` vs struct `key`, `CMD srv` sin CONFIG) + WWO key panic
(`weatherer_wwo.go` panics on empty key) → no desplegar fork rancio ni
build-from-source en este lane. Decisión registrada en
`odd/tasks/decloud-geo-cal.md`.

## WHAT this skill owns

- Proxy vs texto: servir vía gost `:8888` o texto directo.
- Upstream allowlist + postura no-telemetry (`docs/guides/no-telemetry.md`).
- Invocación cliente: `curl wttr.athanor.local`, Breezy apuntando al proxy.

## HOW molds (citar, no duplicar)

- Egress CNP con host-set enumerable `apps/media/beets/base/networking/cnp.yaml:48-54`
  (el molde de ddns-updater que esta linea citaba ya no existe en este repo, 2026-11-26).
- `toFQDNs *` = ONE-label failure: `apps/portfolio-site/base/networking/cnp-cloudflared.yaml`.
- Gost peer `apps/media/gost/base/networking/cnp.yaml:18-21` (media-only hoy).
