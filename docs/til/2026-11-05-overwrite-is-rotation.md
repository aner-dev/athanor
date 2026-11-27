# Sobrescribir es rotar

## Contexto

`mise run host:seed` escribe propiedades del plano host en OpenBao. Escribir un
registro o una propiedad AUSENTE es plomería. Escribir una propiedad PRESENTE
es una ROTACIÓN, con todo lo que eso implica para quien ya tenga el valor viejo.

Parece una distinción de diccionario hasta que te toca pagarla.

## La sorpresa

`bao kv put` sobre KVv2 reemplaza el data completo del registro. Un "seed
chiquito" que setea una sola propiedad de un registro multi-propiedad (como
`secret/data/host/agent/gh`, con seis propiedades) destruye a las hermanas, y
una rotación ciega invalida en silencio lo que el consumidor ya tenga en mano.
El precedente medido en este repo: una rotación de 2026-10 que invalidó el
registro del runner de Forgejo y hubo que deshacer con `bao kv rollback`. Por
eso `bao:converge` lleva `--rotate` más un guard de rotationClass.

La misma trampa tiene cara de concurrencia: check-then-write pierde la carrera.
`host:seed` cierra ambas con CAS: `bao kv put -cas=0` para crear (falla si el
registro apareció entre medio) y `bao kv patch -cas=<versión leída>` para rotar
(falla si alguien rotó desde tu lectura). El `-cas=0` es el flag de "solo
crear", y es lo que vuelve seguro eso de "crear es plomería".

## Qué hacer la próxima vez

- Antes de escribir un registro KVv2, hacele tres preguntas: ¿existe el
  registro?, ¿qué propiedades son mías?, ¿cómo fallo si la respuesta cambió
  debajo mío?
- Una negativa que nombra la propiedad es el resultado correcto; una escritura
  ciega nunca es "solo un seed".
- Si el comando no acepta CAS, no lo uses para registros compartidos. Pedí el
  flag o partí el registro antes de tocarlo.
