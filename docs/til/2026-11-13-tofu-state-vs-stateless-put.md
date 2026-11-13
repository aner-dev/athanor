---
tags: [tofu, state, over-engineering, scope]
---

# El state no era el problema; el scope sí

## Contexto

2026-11-13, post-merge #434. Venía de frenar un `tofu apply` que leía 28 recursos como
"to add" por no haber state, y pregunté si correspondía un lane de state management con
backend en RustFS o en un cloud gratis. Dos scouts midieron ambas vías en paralelo.

## La sorpresa

Las dos vías son **factibles y las dos desproporcionadas** — por razones distintas que solo
se ven midiéndolas:

- RustFS cubre el plano de datos (conditional writes desde #409), pero el state quedaría en
  copia única en un PV local con falla **correlacionada** con la bóveda que describe, sin
  versioning ni respaldo. A medias es peor que nada; bien hecho es un mini-lane de storage.
- R2 gratis funciona (con `skip_s3_checksum` + `use_path_style`), pero exige tarjeta, no tiene
  hard cap de billing, y su bug #4405 deja locks huérfanos que bloquean todo hasta borrarlos
  a mano. B2 ni siquiera implementa conditional writes (501): correría sin lock.
- Y el golpe de gracia: el state de Vault lleva secretos en claro, así que el backend externo
  convierte un problema de "dónde guardo un JSON" en custodia de credenciales con chicken-egg
  (cifrado con KEK de Transit atenúa la confidencialidad, pero no sirve para reconstruir la
  bóveda desde cero porque la KEK vive en la bóveda).

## Qué hacer la próxima vez

1. Antes de proponer un backend, preguntar **qué función del state duele hoy** (drift, destroy,
   lock, mapping). Si la respuesta es "ninguna todavía", el backend es costo sin beneficio.
2. Para documentos PUT-idempotentes con un escritor, el stateless no es chapuza: es el diseño
   correcto con tres precondiciones explícitas (un escritor, sin dependencias, sin destroy).
   Escribirlas es más barato que un backend y es lo que faltaba.
3. El trigger de reapertura se escribe en condiciones, no en fechas: destroy gobernado,
   segundo escritor, recursos no idempotentes, o gate de plan-before-apply.
4. Detalle operativo que me llevo: un state ilegible solo se descubre en el siguiente `plan`
   (cero alertas). Si algún día hay backend, el primer check a automatizar es un `plan`
   periódico, no el backup.

## Operator's words

[ ]
