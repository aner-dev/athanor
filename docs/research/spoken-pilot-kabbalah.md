# Pilot: faster-whisper sobre fixture Kabbalah (GP3 cerrado)

## Setup

- Audio: fixture staging (webm 3.1 GB directo, sin re-encode), 5776 s.
- Modelos: `base` vs `small`, CPU int8, `language="es"`, beam 5.
- Entorno: `uv run --python 3.12 --with faster-whisper --with 'av==14.2.0'`
  (av 19 rompe `decode_audio`: `metadata_errors` removido; av 12 no tiene
  wheels para 3.14 y compilar falla).

## Sizing (excerpt 300 s, t=2841 s)

| Modelo | WALL | RTF | Calidad |
| ------ | ---- | --- | ------- |
| base | 27 s | 0.09 | español sólido, artefactos menores |
| small | 83 s | 0.28 | segmentación algo más limpia |

Full run `base`: 977 segmentos, RTF 0.10, `draft-raw` en
`staging pkm-drafts/qarJcvfwC2A-transcript.md` (99 KB, 00:00→01:36 completo).
Proyección corpus 4.5 h: base ≈ 25 min, small ≈ 76 min.

## Calidad observada (base)

Artefactos típicos, ninguno bloqueante para Q&A: "cumplió su funcional" por
"función" (3 ocurrencias), nombres propios aproximados ("cábala" por
Kabbalah), falsos arranques del habla intactos (ruido honesto, no error).
Términos de dominio correctos: "satán", "brujería", "desequilibrio".

## Decisión

Default producción = **base** (10x tiempo real, calidad suficiente para
preguntas). `small` = opt-in por contenido (música densa, solapamientos).

## GP3: 5 preguntas de éxito (respuestas en el transcript)

1. ¿Cómo empiezan los ataques espirituales? → "por una desviación de tu
   proyecto" (L13).
2. ¿Qué hace el mal cuando hay comprensión? → "cumplió su función y se va /
   se ha retirado" (L97, L1085).
3. ¿Qué patrón describe con las parejas? → se vuelve a elegir el mismo
   desequilibrio hasta aprender; "el tercero... ya no va a tener esos"
   (L1081-1083).
4. ¿Cuándo/cómo fue el encuentro con una "entidad de mal total"? → viaje a
   Jerusalén, grupo de 40-45 personas, "del 2019" (L1097).
5. ¿Qué enseña en el punto marcado t=2841s? → el ejemplo de la pareja
   desequilibrada y el tercer modelo (L1076-1083, marca 00:47:21 exacta).

## Nota de higiene

El transcript completo vive en staging, no se commitea (artefacto regenerable;
el repo guarda la receta, no el producto).
