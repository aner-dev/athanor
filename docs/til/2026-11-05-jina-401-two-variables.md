---
tags: [RSS]
---

# Un 401 no es un dato hasta que separás las variables

## Contexto

Integrando el reader de Jina como capa L4 del stack fetch-resilience: la key
guardada en KeePassXC daba 401 siempre del lado agente, 200 del lado humano,
mismo comando, mismo bus. Seis probes, tres teorías muertas, un loop que pedía
"fixea" a gritos.

## Sorpresa

Eran DOS variables confundidas, no una:

1. **Contenido**: la entry medía 65 chars (las keys clásicas miden 53). Limpieza
   de unicode (un NBSP que `tr` en locale C no pela) la dejó en 64 — y siguió
   401. El hash sha256 coincidía en ambos lados: mismo store, mismos bytes,
   misma respuesta. El "store divergente" era timeline skew en el chat, no
   infraestructura (mismo `BUS`, mismo item path probado).
2. **Activación**: la cuenta muestra la key nueva como inactiva hasta top-up
   ("you'll need to add tokens to use it"), mientras la tabla oficial de
   rate-limits confirma que la free tier EXISTE (reader 20 RPM sin key, 500 RPM
   con free key). Contenido correcto ≠ key activa.

Degradar a keyless (20 RPM) fue la decisión operativa correcta, pero cerrar T1
como "resuelto" con dos variables abiertas era prematuro: degradado ≠
descartado. La key queda opcional-para-si-se-fondea; el test que separa las
variables (pegar 53 pelados → probe) sigue pendiente y es de 2 minutos.

## La próxima vez

- Ante un 401 persistente: `len` + hash del secreto ANTES que teorías de
  transporte. Si el largo no matchea el formato documentado, es contenido.
- `tr -d '[:space:]'` no pela NBSP/ZWSP en locale C; para higiene de keys,
  filtrar por clase (`[^A-Za-z0-9_]`) en vez de por espacio.
- El skew de timeline en chat imita divergencia de stores: re-probar ambos
  lados AHORA, siempre, antes de teorizar.
- Compartir bus D-Bus se prueba con `$DBUS_SESSION_BUS_ADDRESS` + item path,
  no se asume — y una vez probado, no se propone "sync script" para un
  problema de contenido.

## Desenlace (mismo día, post-cierre)

El test sin gate lo resolvió: `len=65` + `probe:402`. 402 = key VÁLIDA, cuenta sin fondos (distinto de 401 = key mala — distinción que habría ahorrado tres rounds). Correcciones al cuerpo: el supuesto 53 era obsoleto (keys nuevas: 65); el pegado manual arrastraba junk, el botón copiar no. La free tier existe (keyless 20 RPM, probado en vivo); la key con 500 RPM necesita fondeo y el fondeo contradice el quota-guard → keyless pasa de degradación a decisión final. T1 cerrado.

## Operator's words

[ ]
