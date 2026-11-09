# Jev shadow completion watcher + ntfy (pipeline del cluster con dashboard)

Header: notificador read-only de completitud T3 (50/50 pares decisión↔acción) vía pipeline del cluster con dashboard. Excluye el hook auto-consult (decisión explícita, scope separado). Productor host vive en `~/sysadmin` (otro clone; BLOQUEADO hasta autorización de paths fuera del repo).

## Specs

- S1: "si, arrancalo y ejecutá de punta a punta." — pipeline completo: productor + dashboard + VMRule + ntfy.
- S2: "docuemtna esta decision de 'host vs in-cluster' en engram y .md de docs/ en algun lado, sirve para un conocimiento y note-taking progresivo de 'ntfy alerts pipeline decisions'!" — entrega: nota viva en `docs/` + mirror Engram.
- S3: "seria mejor pipeline del cluster con dashboard?" (decisión 2026-11-09) — cluster pipeline: el host es obligatorio igual (la data nace en host); el dashboard aporta la curva de pareo (velocidad de colección), no solo el ping.
- S4 (no-go): hook auto-consult diferido — toca garantías fail-open/consult-without-act, ODD separado con verificador propio.

## Tasks

- [ ] T1 — Scouts in-repo (route: delegated, mapping trigger: 3+ áreas + regiones desconocidas). Gate: CERO edits hasta evidencia file:line.
- [ ] T2 — Nota decisión `docs/conventions/ntfy-pipeline-decisions.md` (route: inline, 1 archivo). S2/S3.
- [ ] T3 — Productor host en `~/sysadmin` (route: delegated-direct; BLOQUEADO: autorización escrita fuera del repo). S1.
- [ ] T4 — Dashboard + VMRule in-repo (route: según T1; writer solo si 2+ archivos no-triviales). S1.
- [ ] T5 — Validación L1→L4 local; lane k3d pendiente de autorización (route: inline). Checks, no test runner.
- [ ] T6 — Cierre ODD (route: inline). Veredicto + next.

## Log

- L1 (request verbatim): "si, arrancalo y ejecutá de punta a punta. docuemtna esta decision de 'host vs in-cluster' en engram y .md de docs/ en algun lado, sirve para un conocimiento y note-taking progresivo de 'ntfy alerts pipeline decisions'!"
- L2: decisión host-vs-in-cluster (2026-11-09): pipeline del cluster con dashboard. Fundamento: host obligatorio igual (data en `~/.local/share/jev-shadow/`); el dashboard paga con la curva de pareo (velocidad → decide si hace falta el hook). Costo ~3× (productor + dashboard + regla) aceptado por el dashboard pedido.
- L3: TDD off — docs/dashboards/reglas, sin runner. Checks: validación manifiestos L1→L4 + lane k3d (pendiente autorización); se informa qué corre y qué no.
- L4: delivery forecast <400 líneas (nota + dashboard + regla; productor en otro clone) → single-pr acá, ask-on-risk default. Riesgo: Risk: none en nota; T3/T4 con Risk line propia al cerrar.

## Estado

- Progreso: T1 en curso (2 scouts in-repo en paralelo).
- Bloqueador: T3 requiere autorización explícita de escritura fuera del repo (`~/sysadmin`, paths exactos) — se pide tras T1.
- Next: sintetizar scouts → T2 → pedir autorización T3 → T4 → T5/T6.
