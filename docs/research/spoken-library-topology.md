# Topología spoken-library (ABS ↔ vault ↔ host)

Estado: propuesta para corrección del operador. Nada de esto crea
bibliotecas todavía: la creación va por API cuando este doc esté aprobado.

## Principio (del puente PANSOFÍA, no inventado acá)

El corte semántico (filosofía vs ciencia vs esoterismo) vive en el vault
(P3/P4, silos por dominio). La biblioteca suministra obras completas
citadas por identidad (P0) y nunca lee el vault. Por eso Audiobookshelf
NO se organiza por dominio: se organiza por **tipo de dato**, que es
estable, y el dominio queda donde corresponde.

## Nivel 1 — bibliotecas ABS (tipo de dato, jerarquía más alta)

| Biblioteca | `mediaType` | Contenido | Identidad |
| ---------- | ----------- | --------- | --------- |
| `audiobooks` | `book` | Obras completas adquiridas (vendoreadas YouTube u otras fuentes) | ISBN/OLID si existe; si no, `canal:videoId` provisorio con `provenance: manual` |
| `podcasts` | `podcast` | Seriales por episodio (RSS auto-fetch donde haya feed; YouTube-only via youtube-vendor) | feed URL o `canal:show` provisorio |

Paths (ya existen en el claim, 568:568): `/audiobooks`, `/podcasts`.
Metadata: Open Library primero, BNE/BNMM según idioma (allowlist del
vault); Google Books prohibido por policy; nada Big Tech.

## Nivel 2 — vault (semántica + P3/P4, por dominio)

Cada obra se cita por identidad P0 (nunca por ruta). La nota PKM lleva:

```yaml
origen: vendoreado | transcript-propio   # provenance, no biblioteca
identidad: <OLID ...> | canal:<id>       # P0
dedup: match:<id-texto> | gap            # gate vs biblioteca de texto
watch_status: pending | parcial:<pct> | terminado
```

## Nivel 3 — qué NO es biblioteca

- Los `.md` transcriptos viven en `001 - captura/` → vault, NUNCA en ABS
  (son P1/P3: destilado y crítica, no obra servida).
- La voz del operador (voice memos) siempre es gap: se transcribe sin gate.
- El listening-log (`scripts/sync-listening-log.sh`) apenda hechos de
  progreso (`diario de escucha` automatizado, MOC music dixit); el agente
  enriquece, nunca interroga en origen mobile.

## Compuerta de admisión (ejercida — primera vez)

### Tao Te King (AMA Audiolibros, 1:40 h, audiobook vendoreado)

- a) ¿Qué pregunta de qué dominio la cita? **[OPERADOR: tu pregunta va acá;
  sin esto no hay asiento, por tesis no por prestigio.]**
- b) ¿Cuánto cuesta tenerla? ~100 MB audio + NFO (despreciable en disco).
- c) ¿Cuánto cuesta *leerla*? 1:40 h de escucha + cura de la nota.
- d) ¿Qué se pierde sin tenerla? **[OPERADOR: completar en una línea.]**

Decisión propuesta: entra como `audiobooks/`, identidad provisoria
`AMA Audiolibros:uJEYcCgZ7mI`, `dedup: gap` (salvo que tu biblioteca de
texto ya tenga el Tao — si lo tiene, `match` y no se transcribe).

Misma plantilla aplica a Varita Mágica y Kabbalah (podcast → el segundo
cae en `podcasts/`, no en `audiobooks/`).

## Restricciones heredadas de `~/pkm/music` (leídas, sin fricción)

- Phone = playback endpoint (musicolet como referencia); cero
  tags/análisis/curación en el celular. Nuestro inbox raw + refine-en-PC
  es la misma doctrina.
- `diario de escucha musical` (escala no-me-gusta/trance/aburrirse) ya
  existe como práctica: el listening-log la automatiza, no la reemplaza.
