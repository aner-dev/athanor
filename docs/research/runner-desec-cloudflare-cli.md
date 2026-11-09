# Runner + deSEC + Cloudflare: CLI-first óptimo (sin UI)

Fecha: 2026-11-09. Pregunta: ¿se puede gestionar todo por CLI (runner UUID/TOKEN,
tokens deSEC, tokens Cloudflare) sin mouse-copy en UIs? Respuesta corta: casi
todo sí; lo que queda manual es mintear el primer token con poder de gestión.
Nada de esto crea un skill nuevo: son recetas sobre `gt api`, `curl` y `cf`.

## 1. Forgejo runners — `gt api`, verificado vivo

`gt runner` trae list/view/enable/disable/delete/token pero NO create. El alta
es `POST /api/v1/{admin|user|...}/actions/runners` → `201 + {id,uuid,token}`
(registration-token GET deprecado desde v15). Receta canónica en
`gt-core` SKILL step 8b + README del runner: body por stdin (`--input @-`,
nunca argv), `uuid`/`token` directo a vars, molde stdin de
`scripts/host-seed.sh`, `force-sync`, restart, verify = `declared successfully`.

Verificado 2026-11-09 (read-only, sin registrar nada):
`mise run gt:agent -- api user/actions/runners` → 5 nombres vivos
(4× `athanor-runner`, `athanor-runner-01`). El POST NO se ejecutó a propósito:
es un write que registraría un runner fantasma. Auth: token con `write:user`
(human-issued). Decisión humana pendiente: scope global (`write:admin`) vs
user (`write:user`).

## 2. deSEC — API completa, managing token humano

Tokens: `POST|GET|DELETE /api/v1/auth/tokens/` + policies por rrset; el secreto
se muestra una sola vez. Crear/listar/revocar NO necesita UI. Lo que sí es
humano: tener un token con `perm_manage_tokens` (sin él, 403). Captcha solo en
signup, nunca en tokens.

Verificado 2026-11-09: con el token de cert-manager (`k8s/cert-manager/desec`)
el `GET /auth/tokens/` da `403 Invalid token` (esperado: token DNS-only, sin
manage) y el listado de rrsets de `athanor.fyi` da 404 con ese token scoped
(no perseguido: management calls exigen managing token). Ceremonia en
`homelab-secret-management.md` §7 + fila en el rotation tree. Queda humano:
mintear el managing token una vez y semillarlo (workload tokens con
`perm_manage_tokens: false`, policies + `allowed_subnets` donde aplique).

## 3. Cloudflare — `cf` CLI oficial, `wrangler` no sirve acá

Tokens full-REST (`/user/tokens` list/get/create/update/delete/**roll**/verify,
mirror `/accounts/{id}/tokens`, TTL + IP conditions). `cf` (oficial, beta)
cubre `user|accounts tokens *` + `dns records *`, auth por
`CLOUDFLARE_API_TOKEN` env, `--dry-run` antes de writes. `wrangler` no tiene
dns/zones/tokens (y va en retiro); `flarectl` muerto; no pinnear ninguno.
Verificado 2026-11-09: `GET /zones` → `athanor.fyi` (Zone Read OK);
`GET .../tokens/permission_groups` → 403 (el token actual no gestiona tokens).
`cf` NO instalado acá (verificado: ausente en PATH y mise) — documentado, no
ejecutado; al pinnear, beta exacta + env auth + `--dry-run` obligatorio.
Tensión honesta: mintear exige `User | API Tokens Write`, que la guía
`cloudflare-api-tokens.md` prohíbe como wildcard → mint efímero human-gated
(TTL+IP, se revoca) o automatizar solo `roll`.

## 4. Agente-a-agente Cloudflare — no viable hoy

Agent Lee (dashboard, sin API/CLI, sin acceso a tokens) no es programable; el
Agents SDK hostea *tus* agentes, no habla con el suyo; el MCP server con bearer
es real pero overkill (tofu ya posee los 4 CNAME, túnel outbound-only, un
agente mutando DNS rompería "Tofu provisions, GitOps reconciles"). No hacer.

## Qué NO hacer

- Registrar un runner para "probar" (write real, deja par uuid/token huérfano).
- `cf`/`wrangler`/`flarectl` sin pin, tokens en argv, Global API Key.
- Revocar el managing token de deSEC o el `api-token` de CF sin reemplazo
  semillado (cortás DNS-01 y tofu).
- Abrir issues upstream: runners API existe, permisos en `forgejo#12953`
  (comentar, no duplicar), `gt runner create` improbable (endpoint
  Forgejo-only), deSEC/CF sin gap.
