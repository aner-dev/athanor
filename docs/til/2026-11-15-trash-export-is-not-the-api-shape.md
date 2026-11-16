---
tags: [arr, radarr, api]
---

# La exportación de TRaSH no es la forma del API de Radarr

## Contexto

`mise run radarr:profiles` se ejercitó por primera vez contra el endpoint real (port-forward al pod,
key inyectada por contrato) y devolvió:

```
HTTP 400
$.specifications[0].fields: The JSON value could not be converted to
List`1[Radarr.Http.Client.Schema.Field]
```

Los 36 Custom Formats vendorizados son byte-idénticos a los de TRaSH y **no se pueden POSTear tal
cual**. TRaSH exporta `specifications[].fields` como **objeto**:

```json
{"fields": {"value": 95}}
```

y el API v3 los quiere como **array**:

```json
{"fields": [{"name": "value", "value": 95}]}
```

## Por qué es una trampa

El importador de la propia UI de Radarr hace esa traducción **en silencio**. Como los archivos son
válidos como JSON y la UI los acepta, *parecen* listos para el API. Nada en la documentación de TRaSH
dice que sean un formato de importación de UI y no de API.

Y un mock escrito por uno mismo no lo detecta: el mock acepta lo que uno le enseñó a aceptar. La
única prueba que lo encontró fue el endpoint real.

## Qué queda

- Si un JSON "de importación" va a viajar por API, proyectarlo antes: la forma de la exportación no
  es la forma del contrato.
- El error nombra el path exacto (`$.specifications[0].fields`), así que vale la pena leerlo antes de
  reescribir nada.
- El script proyecta ambos lados — payload y comparación — con el mismo filtro, o la idempotencia se
  rompe en la segunda corrida.
