# docs/adr-decloud-geo — ADR-132 del stack geo

Status: Active
Lane: ~/workspaces/homelab.docs-adr-decloud-geo — branch docs/adr-decloud-geo off forgejo/main

## Specs

S1 — "En cuanto a research, explore, decision, ADR, Architectural Decision, Record, Documentation. O podemos pasar a fase 2 de photon y Valhalla." — el stack geo ya tiene siete PRs de implementación y ninguna decisión escrita; la fase 2 (geocode + routing) y la fase 3 (imagery) necesitan el registro antes de tocar manifests.
S2 — "quiero tener una search bar... ¿Existe una forma foss de replicar la vía más rápida de llegar? Y también la visión del camión que graba la zona... Creo que OpenStreetMaps lo tenía, o no." — tres preguntas que el ADR responde con evidencia: Nominatim (no Photon) es la autoridad de direcciones; Valhalla da fastest route + isocronas en un contenedor; la imagery NO es de OSM (solo link tags) y Panoramax es la única opción self-hostable con read tokens anónimos.
S3 — Excluidos con razón: Mapillary (Meta, token por vista), KartaView (sin mantenimiento desde 2024), glyph server (345 KB de directorio contra 282 MB).

## Tasks

- T1 [x] ADR-132 (5 planos, veredicto por plano, alternativas, consecuencias)
- T2 [x] Fila en `docs/adr/INDEX.md` (dominio Application / geo)
- T3 [x] `scripts/check-adr.sh` 7/7 PASS
- T4 [ ] Push + PR

## Log

L1 — 2026-11-18: el operador pregunta si faltan research/ADR o conviene saltar a fase 2. Respuesta: los dos, y el ADR primero — es el que evita re-litigar cada plano.
