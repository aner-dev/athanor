---
tags: [arr, secrets, verification]
---

# `pod Running` no es evidencia después de cambiar una referencia a un Secret

## Contexto

Radarr quedó con `RADARR__AUTH__APIKEY` apuntando al Secret `radarr-secrets`, el ExternalSecret
sincronizó (`SecretSynced`), el pod estaba `Running 1/1`, y adentro la env tenía exactamente los 64
bytes esperados (`printenv … | wc -c` → 65, con newline).

Y **todos** los requests devolvían 401, incluido el de la key inyectada.

El nombre de la variable era correcto (wiki de Servarr, namespace `AUTH`), el valor era correcto, y la
app igual la rechazaba: **la env se aplica al arrancar el contenedor**, y ese pod había nacido antes de
que la key fuera efectiva. Un `kubectl rollout restart` lo pasó a **200** sin tocar nada más.

## Por qué importa

Es una falsa evidencia perfecta: `pod Running`, `ESO Ready`, `printenv` correcto y aun así el sistema
no funciona. Cualquier verificación que se apoye en «está arriba» y «la variable está» concluye que
está sano. Lo que lo delató fue un **probe por efecto** contra el endpoint que la key protege.

Y explica un caso que parecía bueno: Lidarr pasó al primer intento porque su pod había rotado *después*
de que la key aterrizara.

## Qué queda

- Después de cambiar una referencia a un Secret (o cualquier env que la app lea solo al inicio), la
  evidencia es **el pod naciendo después del cambio**, no el pod estando arriba.
- La verificación correcta es el probe por efecto: `200` con la key inyectada y `401` sin ella. Un
  `printenv` prueba que la variable llegó, no que la app la acepte.
- Si dos consumidores de la misma key se comportan distinto, la diferencia está en *cuándo* arrancó
  cada pod, no en la key.
