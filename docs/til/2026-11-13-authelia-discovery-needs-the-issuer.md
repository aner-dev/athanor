---
tags: [RSS]
---

# Authelia no sirve el discovery por HTTP plano: el issuer se deduce del request

## Contexto

Forgejo 17 necesita `--auto-discover-url` para OpenID Connect (ignora `--use-custom-urls`, medido
antes). Cuando el pod no pudo alcanzar `https://auth.athanor.local` —la VIP del Gateway interno— la
alternativa natural pareció obvia: apuntar el discovery al Service in-cluster, por HTTP plano, sin
TLS ni Gateway de por medio.

```
autoDiscoverUrl: http://authelia-authelia.authelia.svc.cluster.local:9091/.well-known/openid-configuration
issuer (esperado): https://auth.athanor.local
```

## La sorpresa

Responde **400**, no 404 ni timeout:

```
error="invalid X-Forwarded-Proto header value 'http'"
"Error occurred determining the effective issuer for this request"
```

Medido en contenedor descartable con `ghcr.io/authelia/authelia:4.39.24`, cuya configuración era el
ConfigMap que renderiza el chart **byte a byte** (no una reconstrucción): el mismo documento, con los
headers `X-Forwarded-Proto: https` y `X-Forwarded-Host: auth.athanor.local`, contesta 200 con el issuer
correcto.

El motivo no es un flag mal puesto: **Authelia deriva el issuer del propio request**. Lo calcula desde
`X-Forwarded-Proto`/`X-Forwarded-Host` contra la cookie de sesión (`domain: athanor.local`,
`subdomain: auth`). Sin headers de proxy confiable, proto = `http` ⇒ `${esquema}://auth.athanor.local`
no coincide con lo configurado ⇒ se niega. **El issuer no es configurable: se deduce.** Cualquier
diseño que pida el discovery por HTTP plano muere en ese 400, y muere *fail-closed*, que es correcto
pero indistinguible de "no hay red".

## Lo que sí funciona sin headers de proxy (medido en el mismo fixture)

| Endpoint | Sin `X-Forwarded-*` | Por qué |
|---|---|---|
| `/.well-known/openid-configuration` | **400** | necesita el issuer |
| `/api/oidc/authorization` | **400** | necesita el issuer |
| `/api/oidc/token` | 401 con credenciales **erradas** | esa 401 es una salida **temprana** por credencial inválida, antes del chequeo de issuer — **no** prueba que el token no necesite el issuer (ver corrección abajo) |
| `/api/oidc/userinfo` | 400 con bearer falso (correcto) | autentica por token |

Esa asimetría es la que habilita el diseño de endpoints partidos que ya usa Grafana: el navegador va
al issuer público (el Gateway manda los `X-Forwarded-*`), y las llamadas server-to-server van al
Service in-cluster por HTTP.

## Corrección (2026-11-14, en vivo): el token SÍ necesita el issuer

Este TIL afirmaba que `token` y `userinfo` no necesitaban el issuer porque respondían 401/400 sin
headers de proxy. Eso era una lectura equivocada: **esas respuestas son salidas tempranas por
credencial inválida**, antes de que Authelia determine el issuer. Con un cliente válido y un código
real, el chequeo ocurre y **rechaza**:

```
level=error msg="Access Request could not be processed"
  error="invalid X-Forwarded-Proto header value 'http'" method=POST path=/api/oidc/token remote_ip=10.42.x.x
```

Lo que el usuario ve del otro lado es el error genérico de go-oauth2:
`invalid_request ... Make sure that the client you are using has exactly whitelisted the redirect_uri`
— que apunta al `redirect_uri` y **no** al problema real. Es la segunda vez en dos días que un mensaje
de Authelia señala la capa equivocada.

Consecuencia de diseño: **"todo por HTTP plano al Service in-cluster" no es una opción para ninguna pata
server-side.** Un documento de discovery derivado que anuncie `token_endpoint`/`userinfo_endpoint` en el
Service HTTP queda inalcanzable por esta razón, así que el discovery estático sólo sirve si sus
endpoints siguen siendo los públicos por HTTPS.

Lección de método, más general que este caso: **un 4xx temprano no demuestra nada sobre las capas
posteriores de validación.** Para saber si una capa exige algo, hay que llegar hasta ella con una
request que pase las anteriores.

## Qué hacer la próxima vez

Para una app que **exige discovery** (Forgejo), hay tres formas y sólo dos son vivas:

1. **HTTPS al issuer público por el Gateway** — correcta conceptualmente, pero depende del datapath
   pod→Gateway (sin veredicto todavía; ver `2026-11-13-no-pod-route-to-internal-gateway.md`).
2. **Discovery estático servido in-cluster**: un JSON con `issuer: "https://auth.athanor.local"` y
   `token_endpoint`/`userinfo_endpoint`/`jwks_uri` apuntando al Service HTTP in-cluster. Funciona
   porque el documento no lo sirve Authelia (no hay derivación de issuer) y los legs que sí van a
   Authelia son los que no la necesitan. Costo: una pieza estática más y mantenerla sincronizada.
3. **HTTPS directo al Service in-cluster** — muerta: el certificado es para `auth.athanor.local`, no
   hay SAN para el FQDN del Service y el CLI no tiene skip-verify para discovery.

Regla corta: **el discovery de Authelia sólo existe donde el issuer puede deducirse.** Si el request no
puede probar que llegó por HTTPS al host correcto, no hay documento que servir.

## Operator's words

[ ]
