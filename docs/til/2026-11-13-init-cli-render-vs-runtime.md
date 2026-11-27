---
tags: [RSS]
---

# Un flag que el chart emite no es un flag que el binario acepta

## Contexto

PR #430 cableó el login OIDC de Forgejo con el bloque `gitea.oauth` del chart. El
chart no escribe `app.ini` para eso: su init container `configure-gitea` ejecuta
`gitea admin auth add-oauth` en cada arranque. El render lo probaba: la invocación
salía con los flags esperados. Merge, reconcile, y el pod quedó en
`Init:CrashLoopBackOff` — con estrategia `Recreate`, el forge se cayó entero.

## Los dos hechos

**1. El nombre del provider es case-sensitive, y el error miente.**

```
gitea admin auth add-oauth ... --provider "openIdConnect"
→ Command error: auth source is not activated
```

`openIdConnect` (I mayúscula) no reporta "provider desconocido". Reporta que la
fuente **no está activada**, que suena a permisos, a admin faltante o a un bug de
estado. Con `openidConnect` (d minúscula) el chequeo de activación pasa y aparece el
error real:

```
→ Command error: invalid Auto Discovery URL: (this must be a valid URL ...)
```

O sea: el primer mensaje no describe el problema, describe *dónde quedó el flujo
cuando ya había fallado*. El identificador no reconocido deja la fuente sin provider
y la validación siguiente se queja de otra cosa. Medido en contenedor descartable con
`code.forgejo.org/forgejo/forgejo:17.0.1-rootless`.

**2. Para OpenID Connect, `--use-custom-urls` no aplica.**

El flag existe en `--help` como "(option for GitLab/GitHub)". Con
`--provider openidConnect` el CLI exige `--auto-discover-url` igual, aunque le pases
`--custom-auth-url`/`--custom-token-url`/`--custom-profile-url`/`--custom-email-url`.
Consecuencia de diseño: un pod que hable OIDC contra este IdP necesita resolver y
**pedir** el discovery server-side, es decir DNS del issuer, la CA interna en el
trust store de la imagen y un lane de egress. No hay atajo por HTTP in-cluster.

## La regla que sale de acá

**El render prueba que el valor se emite; el runtime prueba que el binario lo
acepta.** Para valores de chart son la misma cosa. Para un CLI dentro de un init
container no lo son: el chart puede emitir exactamente lo que escribiste y el
binario rechazarlo en el arranque, donde según la estrategia de deployment ya no hay
pod viejo sirviendo.

Prevención, en orden de costo:

1. Si el cambio toca un init container o el script de arranque de un chart, se
   ejecuta el comando en un contenedor descartable con la **imagen pineada** (segundos)
   o en el lane k3d (minutos). No alcanza `helm template`.
2. Si el binario acepta el comando pero el flujo depende de red (discovery, tokens),
   el contenedor no alcanza: hace falta el clúster desechable, porque DNS, CA y CNP
   sólo existen ahí.
3. Un mensaje de error que no nombra la causa hay que leerlo como "esta capa no es la
   que falló". En CLIs con identificadores, probá el identificador antes de dudar de
   permisos.

## Operator's words

[ ]
