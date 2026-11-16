---
tags: [secrets, convergence, observability]
---

# Una salida de fase de plan que imita un efecto secundario

## Contexto

`bao-converge` imprime `+ <path> <propiedad> created len=N` **durante la fase de plan**, mientras
el `bao kv put` real ocurre mucho después. Un run que muere planeando deja esa línea en pantalla:

```
  + k8s/media/radarr api_key created len=64
ERROR read: cannot read secret/k8s/victoriametrics/victoriametrics: ... no such host
```

Leí la primera línea, la declaré "secreto entregado", abrí un PR sobre ella — y el payload **no
existía**. Si ese PR se mergeaba, el pod consumidor quedaba en `CreateContainerConfigError`.

## Por qué pasa

Porque el plan y la escritura comparten vocabulario. `created`, `rotated`, `added` describen un
efecto; si se imprimen antes de que el efecto ocurra, la salida miente sobre el estado del mundo. Y
miente de la peor forma: **con la misma frase exacta que usa cuando no miente**.

El script sí cumplía su promesa de control de flujo ("nothing is written until every record has been
planned successfully"). Lo que no cumplía era decirlo en la salida.

## Qué queda

- **La salida de un plan no puede usar el vocabulario de su efecto.** Si querés describir la
  intención, prefijala (`plan +`), o mejor: no la muestres hasta que el plan se acepte.
- **Un resumen al final es la única prueba de que la fase de escritura corrió.** Sin
  `==> Done: created=… rotated=… preserved=…`, cualquier línea por registro es una intención.
  Preguntá por ese resumen antes de creer cualquier afirmación.
- **El camino de aborto debe decir qué NO pasó.** "ERROR …" solo dice que algo falló; agregar
  "nothing was written: the run aborted during PLANNING" es el dato que el operador necesita para
  decidir si re-corre.
- Corolario para gates: un chequeo puede estar bien y su *reporte* estar mal, y el reporte es lo que
  el humano usa para decidir.
