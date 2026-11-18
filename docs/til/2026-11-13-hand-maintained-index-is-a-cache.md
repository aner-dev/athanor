---
tags: [RSS]
---

# Un índice escrito a mano es un caché: si no lo validás por diff, miente

## Contexto

`docs/til/README.md` tiene un `## Index`: una lista a mano, un `- archivo.md` por nota. La regla del
contrato es simple («un archivo por sorpresa, fechado») y agregar la línea es parte del trabajo.

Al cerrar una tanda de notas de incidentes, alguien notó que su nota nueva no estaba listada. Una más
entre ciento y pico: parecía un olvido puntual.

## La sorpresa

No era un olvido: eran **21**. El índice tenía 103 entradas para 124 archivos en disco.

```
indexados: 103 | en disco: 124 | faltan: 21
```

Y no faltaba cualquier cosa: faltaban **todas** las notas de las últimas dos semanas — las que salieron
de incidentes, caídas y lanes apurados. Justo las que alguien sale a buscar cuando algo se rompe otra
vez.

El patrón es el punto: un índice manual se actualiza cuando hay calma, y las notas se escriben cuando
hay incendio. La deriva no es aleatoria, **se concentra exactamente en lo más valioso**.

## Por qué nadie lo vio

Porque **es invisible desde adentro**. Abrir `README.md` y leerlo no revela nada: las 103 líneas que
están se ven impecables. El hueco sólo existe en la relación entre el índice y el directorio, y esa
relación no está escrita en ningún lugar hasta que alguien la calcula.

Peor: el índice es la puerta de entrada. Una nota sin listar no se encuentra buscando *en* el índice —
o sea que el índice no estaba incompleto, estaba **mintiendo por omisión** sobre lo más reciente.

## Cómo se arregla y cómo se detecta

Detección: `scripts/check-til-index.sh`. Compara el índice contra el directorio y cubre **tres** clases
de deriva, no una:

- notas en disco sin bullet (la que me costó 21 entradas);
- bullets que apuntan a archivos inexistentes;
- notas listadas dos veces.

El `comm -23` de una línea que publiqué primero **sólo ve la primera clase**: con un duplicado en el
índice no reporta nada y con un bullet huérfano lo reporta como si la nota faltara. Lo escribí acá, un
worker lo midió y lo dejó en el script; la regla que queda es que el detector sea código ejecutable, no
un one-liner copiado en un documento.

Arreglo: indexar lo que falta, y después cambiar el hábito, no la herramienta: **la línea del índice se
agrega en el mismo commit que la nota**. Si se deja «para después», el después es un incidente, y el
incidente es exactamente cuando nadie la agrega.

## La regla

**Cualquier lista escrita a mano que describa el contenido de un directorio es un caché, y un caché sin
validación deriva.** O se genera sola, o se valida por `diff` en algún check periódico. Y cuando
deriva, no deriva parejo: se cae primero lo que se escribió con apuro — que es lo que más importa.

Es la misma forma del problema que `secrets/contract.yaml` ↔ `ExternalSecret` (`unknown-manifest` /
`missing-manifest` por `bao:audit`): ahí la deriva se detecta porque el audit compara las dos puntas.
Un índice sin ese chequeo es el mismo bug con menos consecuencias visibles, y por eso tarda más en
notarse.

## Operator's words

[ ]
