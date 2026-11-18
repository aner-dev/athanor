# Cine Harness — decisión P2/P4/compuerta/paths

Aplica el Learning Intent (Pansofía: `200 - memoria/SILO - pkm/glosario del vault.md:41-46`, puente `000 - objetivos/puente pansofia biblioteca.md:27-69`) al cine. Planos P0 identidad / P1 bibliografía caché / P2 recepción ajena rentada / P3 erudición vault / P4 recepción propia owned. Biblioteca nunca lee el vault.

## 1. P2 — multi-fuente con curaduría agéntica (recomendación: SÍ)

| Fuente | Tipo | Qué mide | Ownership | Fit Pansofía | Costo atención | Veredicto |
|---|---|---|---|---|---|---|
| Metascore | agregado prensa | consenso crítico ponderado | P2 rentado | medio — aplana matices | bajo | IN — número de contexto, no dato |
| Sight & Sound (BFI) | encuesta/ensayo decenal + revista | canon crítico erudito | P2 rentado | alto — es canon citado | medio | IN — referencia canon |
| Senses of Cinema | journal open | ensayo largo, cine arte/experimental | P2 rentado | alto — profundidad erudita | alto | IN — P3-adjacent |
| MUBI Notebook | revista/ensayo | cine arte, mirada auteur | P2 rentado | alto | medio-alto | IN — curaduría |
| Criterion essays | ensayo editorial | contexto histórico/autoral | P2 rentado | alto | medio | IN cuando existe |
| Letterboxd popular | rating + listas masa | gusto popular agregado | P2 rentado | bajo — opinión popular | bajo | IN solo como termómetro popular, jamás criterio |
| TMDb popularity | métrica plataforma | tracción, no calidad | P2 rentado | nulo | bajo | OUT como criterio, solo P0/P1 join key |

Decisión: ninguna fuente sola alcanza. El agente las cuerea todas (fetch P2 → normaliza por instrumento → filtering curado con provenance por score) y guarda solo el agregado con instrumento visible. Regla: un score sin su instrumento no es dato.

## 2. P4 — Letterboxd explicado + decisión

Letterboxd = diario + listas + ratings sociales con export CSV propio (`letterboxd.com/user/exportdata/`). API cerrada por policy: deniega data-analysis, LLM/GPT, proyectos personales (`letterboxd.com/api-beta/`). O sea: podés sacar TU data a mano, pero no hay integración agéntica legal/mantenible.

Encaje con tu intent: vos no querés poner tu data ahí, y tenés razón — P4 es lo único que poseés del todo (`puente:66-69`), no se alquila. Letterboxd queda como resource popular más: se consulta a mano para descubrir listas, se importa el CSV como semilla si algún día lo usás, nada automático, nada bidireccional.

Decisión P4: stub auto desde watch-state Jellyfin → nota vault (`t-pelicula`: tmdb_id/tconst/Q-id/citada_por/rating/fechas) + recepción escrita a mano. Export Letterboxd solo manual y opcional.

| Opción P4 | Ownership | Automatizable | Fit intent | Veredicto |
|---|---|---|---|---|
| A. Letterboxd export manual | owned CSV | no | medio — depende de renting previo | BACKUP manual |
| B. Watch-state Jellyfin → stub vault | owned md | SÍ (webhook/evento) | alto — crea dato nuevo sesión↔obra↔nota | ELEGIDA |
| C. Solo manual Obsidian | owned md | no | alto pero no escala | complemento, no base |

## 3. Compuerta

| Modo | Regla | Pro | Contra | Veredicto |
|---|---|---|---|---|
| A. Estricta día 1 | sin cita de dominio no entra | atiende "atención escasa", evita hoarding | biblioteca inicial rala | ELEGIDA como norma |
| B. Permisiva poblar | entra todo, se filtra después | Jellyfin lindo rápido | rompe puente:29, deuda P2 sin P3/P4 | NO |
| C. Mixta | estricta + cupo acotado inicial (ej. 30 obras seed citadas) | desbloquea L4 sin romper criterio | exige lista seed explícita | ELEGIDA como arranque |

## 4. Paths

| Opción | Path | Pro | Contra | Veredicto |
|---|---|---|---|---|
| A. youtube/ como TV Show by Date | `/data/media/youtube/tv_shows/{show}/Season {yyyy}/sYYYY.eMMDDHH - {title}` | Respeta preset ytdl-sub, no pelea con Radarr | — | ELEGIDA |
| B. youtube/ dentro de cine | mismo pool que movies/ | — | contamina P0 cine, rompe naming SSOT Radarr | NO |
| C. Biblioteca cine separada | `/data/media/movies/` solo Radarr | P0 cine limpio | exige Radarr writer activo | ELEGIDA en paralelo |

## Recomendación final de implementación

Fase 0: vocab fijo (Jellyfin, Cine Harness) + registrar `youtube/` en topology + ADR-114 + template `t-pelicula`.
Fase 1: Radarr writer P0/P1 + Jellyfin L4 reader + Bazarr subs (único lever learning cableado).
Fase 2 SRC propio en orden: (1) `cine:fetch → manifest → duckdb → stub`, (2) proyección + drift detector (no bidireccional), (3) watch-state importer, (4) compuerta linkage citada_por.
Nada de TMM/MediaElch/FileBot dentro de `/data/media` (rompen hardlinks, pelean con Radarr).

## Addendum 2026-11-18 — Letterboxd via Tor+VPN y snapshot one-time

Decisión: browsing manual vía Tor Browser + VPN SÍ para investigación puntual, sin login atado a identidad. No aporta al harness, no se automatiza, no se cablea.

Snapshot one-time de toda la DB Letterboxd: NO. Motivos: (1) sin API pública para ese uso — deniega data-analysis/LLM/personal por policy, (2) scraping bloqueado por ToS y rate-limits, (3) tamaño/ruido inviable para ROI, (4) opinión popular ya cubierta mejor por datasets públicos con timestamp: IMDb public datasets (title.basics + title.ratings) + TMDb daily exports + listas curadas Letterboxd puntuales. Si se quiere termómetro popular air-gapped, vendorear esos dumps con fecha + sha256, no scrapear Letterboxd.

## Fase 0 — template `t-pelicula` (spec, el .md vive en el vault)

```yaml
tmdb_id: 0        # P0 identidad cine, nunca ruta
tconst: ""        # P0 backup (IMDb)
qid: ""           # P0 backup (Wikidata)
citada_por: []    # compuerta: paths del vault que citan la obra
rating: null      # P4 propia, escala vault
visto: []         # sesiones fecha + capítulos
fuentes_p2: []    # agregado con instrumento visible
```

Regla: el stub se genera desde el manifest (P0/P1), la recepción se escribe a mano. Nada bidireccional hacia `/data/media`.
