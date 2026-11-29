# TIL 2026-11-28 — ZeroClaw dashboard pide 6 dígitos, el gateway emite 32

Status: medida en vivo, 2026-11-28. zeroclaw 0.8.7 (99bd353), gateway en
`100.64.0.2:42617` (tailnet-only bind, S5).

## Síntoma

El PairingDialog del dashboard muestra `placeholder="6-digit code"` con
`maxLength={6}` (bundle `index-B-CcNnam.js`), pero el único código que el
gateway sabe emitir por defecto tiene 32 caracteres (`POST /pair` con header
`X-Pairing-Code`). El código largo no entra en el campo; reintentar no sirve.

## Causa

Staleness del frontend, no error del operador. El mismatch está documentado
upstream en `zeroclaw-labs/zeroclaw#11648` (cerrado post-0.8.6), pero el
diálogo de 6 persiste en 0.8.7. Del lado gateway no hay segundo setting:
**todo** código sale de `PairingCodePolicy` (default 32 alfanuméricos,
rango 6..128) vía `PairingGuard` — startup code, `get-paircode --new`,
`POST /api/pairing/initiate` y el rotate-device flow. Además,
`GET /pair/code` devuelve `pairing_code: null` cuando el gateway ya está
pareado, así que el diálogo no puede auto-abastecerse.

## Fix aplicado (corto, reversible, documentado upstream)

La propia doc de `PairingCodePolicy` bendice la forma legacy
("Exact legacy behaviour. Only for local, short-lived pairing"):

```toml
[gateway.pairing_code]
length = 6
charset = "numeric"
```

Secuencia: edit config → restart gateway → `POST /api/pairing/initiate`
con bearer → `647324` → tipeado en el dashboard del celu → paired.
Verificado por efecto: `GET /api/devices` → `count: 2`
(`Firefox on Android` desde `100.64.0.3`, paired 18:45) y
`/health` → `paired: true` persistido tras restart.

## Trampas pisadas

1. El código es **por-boot y de un solo uso**: el primer código murió con el
   restart y dio `Invalid pairing code`. Siempre usar el del arranque vigente.
2. `pkill -f "zeroclaw gateway start"` se mata a sí mismo (la firma matchea
   el propio comando). Matar por PID exacto o verificar con `pgrep` después.
3. `zeroclaw gateway get-paircode` falla con
   `Admin endpoints are restricted to localhost` porque el gateway bindea
   tailnet. Fallback que el propio log imprime: admin token en
   `~/.zeroclaw/data/gateway-admin.token` (nunca `cat`, nunca al chat).

## Deudas abiertas al escribir esto

- Revertir la policy a 32 tras el pairing (código corto = ~19.9 bits +
  rate limit 10/min; aceptable solo tailnet-local y corto).
- Rotar el bearer `zc_` (transitó por transcript) y cualquier token que
  haya cruzado pantallas/notificaciones del celu.
- Candidato a issue upstream: el diálogo de 6 sigue en 0.8.7 pese a #11648.

## Cierre 2026-11-28

Issue publicado con autorización humana explícita: `zeroclaw-labs/zeroclaw#12783`
(`PairingDialog still caps at 6 digits in 0.8.7…`, follow-up a #11648),
vía `gh:agent` como `aner-dev`. L21 del task doc lleva la misma referencia.

## Causa raíz del `[error]` de credenciales (misma sesión)

Falla encadenada, no una sola causa:

1. **Modelo retirado.** El slot apuntaba a `minimax-m2.7`, que ya no existe
   (hoy: `minimax-m3`, `m3.1-flash`, `deepseek-v4.1-flash`). Fix: JSON Patch
   `providers.models.opencode.go.model` → `deepseek-v4.1-flash` (el humano lo
   eligió; ya lo había probado vivo en T2). Sin restart.
2. **`x-opencode-session` faltante.** El lane zen Go rechaza chat sin ese
   header (`MissingSessionID`). El schema del slot solo expone `uri`+`model`,
   pero el binario documenta `extra_headers` para auth bridges → Patch
   `extra_headers.x-opencode-session = honor-phone-1`. Un shim proxy local
   (inyectaba el header) funcionó pero se descartó por pieza móvil de más.
3. **Key ignorada.** `auth=no` medido en el shim: zeroclaw no lee
   `$OPENCODE_API_KEY` y la familia no tiene `api_key_env`. Fix:
   `zeroclaw config set ...api_key` con input enmascarado en terminal humana
   + restart (a partir de ahí el restart lo hace cualquiera, la key está en
   el archivo 600). Desviación de S2 asentada: la key quedó duplicada en
   `~/.zeroclaw/config.toml`; rotar/borrar en closeout, decisión humana.

Trampas: `GET /pair/code` da null estando pareado; `pkill -f` se suicida
(ver arriba); el catálogo `/models` 200 no prueba la key (los decisions/
embeddings no piden sesión; el chat sí).

## Cierre pairing (misma sesión)

- Policy 6 revertida a default 32 (sección fuera + restart pid 6007).
- Rotación completa: revocados bearer del transcript, token del celu
  pre-revert y 1 pairing duplicado (el curl de Termux se ejecutó en el host
  por error; su token salió truncado, inservible). Final: 2 devices.
- Bearer vigente solo en `/tmp/zc-bearer` (600). `paired:true` sobrevive
  restarts. Trampas nuevas: pidfile con prefijo mata el `kill`; el lock
  `.lifecycle/config-lifecycle.lock` muere con el dueño (no tocar a mano).
