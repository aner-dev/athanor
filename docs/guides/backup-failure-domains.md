# Qué se pierde si se muere algo — dominios de falla

Guía humana, sin jerga. Responde una sola pregunta, la que decide si un backup sirve:
**cuando algo se rompe, ¿qué vuelve y qué no vuelve nunca más?**

No es una guía para autores de manifiestos. Para las clases RPO/RTO y qué lane satisface
cada una, ver [backup-lanes.md](../conventions/backup-lanes.md). Esta página es para
entender el riesgo antes de decidir cuánto invertir en cubrirlo.

## Las tres preguntas que hay que poder contestar

Para cualquier workload, en este orden:

1. **¿Qué se pierde si se borra el pod?** — Casi siempre nada: Flux reconstruye desde git.
   Si la respuesta es "nada", el workload es desechable y no necesita lane.
2. **¿Qué se pierde si se muere el disco (PVC)?** — Acá aparece el dato que importa. Todo lo
   que esté guardado sólo ahí se pierde. La pregunta siguiente es si hay una copia **en otro
   lugar**, no si hay una copia.
3. **¿Qué se pierde si se muere el nodo entero?** — Es un clúster de un solo nodo. Todo lo
   que viva en disco local del nodo se pierde junto. La única defensa es una copia fuera
   del nodo, y "fuera del nodo" incluye un bucket externo o un disco que puedas desenchufar.

## Los tres círculos de pérdida

| Se rompe | Qué sobrevive | Qué se pierde | Te salva |
| --- | --- | --- | --- |
| **Un pod** | Todo | Nada (Flux reconcilia desde git) | Nada, por diseño |
| **Un PVC** | Lo que tenga copia en otro dominio | Los datos que sólo vivían ahí | La lane de ese workload, si existe |
| **El nodo** | Sólo lo que esté fuera del nodo | Todo el disco local, incluidos los backups locales | Una copia offsite |

El error que hay que evitar: creer que "hay backup" porque hay un job que termina en verde.
Un backup en el mismo disco que el original no es un backup — es una segunda copia que se
muere en el mismo evento. Eso es **1-0**, no 3-2-1.

## Cómo leer un workload en treinta segundos

```sh
# 1. ¿Su PVC tiene lane? (un schedule que lo incluya)
kubectl -n velero get schedule -o custom-columns='NAME:.metadata.name,SCHEDULE:.spec.schedule'
kubectl -n velero get schedule <nombre> -o jsonpath='{.spec.template.includedNamespaces}'

# 2. ¿Dónde escribe esa lane? Si es el mismo bucket/PVC que el original, no cuenta.
# 3. ¿Existe una copia fuera del nodo? Buscá la pierna offsite, no la local.
```

Si las tres respuestas no están escritas en algún lado, el workload **no está cubierto**, sin
importar lo que diga el job.

## Estado actual del clúster — hallazgos medidos

| Workload | Datos | Lane | Dominio de la copia | Veredicto |
| --- | --- | --- | --- | --- |
| Ente — Postgres | DB cifrada | Barman, WAL continuo, 30d | **mismo PVC `rustfs-data`** | RPO minutos, pero comparte dominio con el original |
| Ente — fotos | `athanor-vault` | **ninguna** | — | **se pierden todas** |
| Arr stack / media | re-descargable | n/a | n/a | reconstruible, por diseño |

El hallazgo que importa: los backups de la DB y las fotos viven en **el mismo PVC de 100Gi**.
Si ese disco se pierde, se pierden las fotos y también los backups que iban a rescatarlas.

## Lo que hay que decidir (y lo decide el humano, no el agente)

Por cada workload irreemplazable —fotos, bóveda de contraseñas, estado de identidad—:

1. **¿Cuánto de eso podés perder?** Un día de fotos, o ninguna. Ese número es tu tolerancia,
   no un parámetro técnico.
2. **¿La copia vive en otro dominio?** Si no, el número anterior es infinito en la práctica.
3. **¿Cuánto tiempo aceptás para volver?** Horas manuales, o minutos automáticos. Automatizar
   antes de medirlo es optimizar a ciegas.

Sin esas tres respuestas por escrito, un drill de restauración sólo prueba que el mecanismo
funciona contra los datos que todavía existen. Es útil, y no es lo mismo que durabilidad.
