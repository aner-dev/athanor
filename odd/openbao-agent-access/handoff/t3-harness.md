# Handoff T3 — harness + skills + docs apuntan a la ruta declarativa

Objetivo (S3, S4): ningún `die` ni troubleshooting manda al humano a levantar el
forward a mano como primer movimiento. Cada mensaje nombra
`BAO_ADDR=https://bao.athanor.local` como primera opción y deja el
`kubectl port-forward` como break-glass explícito.

## Cambios (archivo:líneas, post-edición)

Harness (`die` / guía de conectividad):

- `scripts/gh-harness.sh:376` — `resolve_agent_token`: la ruta es el primer
  movimiento, el forward break-glass.
- `scripts/gh-harness.sh:457` — broker credentials: mismo orden (ruta primero).
- `scripts/gt-harness.sh:104` — registro Forgejo: ruta primero, forward
  break-glass, y el fallback a keyring sigue siendo negativa.
- `scripts/host-mint.sh:160` — admin credential: ruta primero, forward
  break-glass.
- `scripts/host-seed.sh:160` — la negativa a escribir a ciegas ordena los checks:
  conectividad por ruta primero, después `bao status`. (No culpaba al forward,
  pero era el mismo punto ciego.)

Mise tasks (header comments + mensajes):

- `mise/tasks/system/gh-agent:17-23` — el header explica que el default del repo
  es loopback y sólo responde con forward; la ruta es la primera opción.
- `mise/tasks/system/gt-agent:13-19` — ídem.
- `mise/tasks/cluster/podman-login-forgejo:15-21` y `:57` — ídem, más el `die`.
- `mise/tasks/cluster/bao-verify:12-14` y `:37` — nota de reachability en el
  header y orden de checks (`BAO_ADDR` antes que el token) en el `BAD STALE`.

Skills:

- `.agents/skills/bao-operator/SKILL.md:46-73` — nueva sección
  **Connectivity: the route first, the forward as break-glass** con el archivo de
  la ruta, DNS/TLS, la evidencia por efecto, el flap de Envoy, y la aclaración de
  que cambiar el `[env]` necesita ADR.
- `.agents/skills/vault-batch/SKILL.md:33-37` y `:43-47` — la ruta va dentro del
  mismo batch (no cuesta pop-up), y el patrón exporta `BAO_ADDR` a la ruta.
- `.agents/skills/gh-core/SKILL.md:231` — fila de troubleshooting: address/route
  antes del token, forward break-glass.
- `.agents/skills/pki-rotation/SKILL.md:48-49` — fila nueva de ruta primero; la
  fila del forward queda como **break-glass detrás del route health check**.
  `:49-50` reworded (`forward is up` → `route answers`).

Docs:

- `docs/guides/github-credentials-runbook.md:385` — mismo arreglo de orden.
- `docs/conventions/rustfs-ops.md:124-132` — la sesión OpenBao para
  `bao kv patch`: ruta primero, loopback + forward break-glass, y el orden de
  diagnóstico por transporte/404/403.
- `docs/research/gentle-shell-search-observability.md:80` — la fila del inventario
  ya no normaliza el loopback: `https://bao.athanor.local` por `HTTPRoute openbao`,
  loopback sólo detrás de un forward manual.

## Fuera de superficie (reportado, no editado)

- `docs/guides/gt-agent-skills.md:161` — misma frase "the port-forward is down"
  como causa. No está en los allowed edit surfaces de T3.
- `docs/conventions/host-credential-standard.md:59-69` — el mapa de credenciales,
  señalado en T1 como sin columna address/route.
- `docs/conventions/rustfs-ops.md:193` — `rc alias set … # port-forward first` es
  el túnel del S3 de RustFS, no OpenBao: sin ruta que promover (el hostname
  resuelve al console `:9001`), se queda efímero.

## Restricciones respetadas (S8)

- Cero valores de secretos impresos; cero lecturas de SOPS/`.sops.yaml`/`Secret .data`.
- Cero fetches de root token; cero llamadas a `bao:auth`.
- No se tocaron `tofu/openbao/*/variables.tf`, `pki.tf`, `.teller.yaml` ni los
  defaults de `mise.toml:[env]` — sólo mensajes, comentarios y docs.

## Verificación

`bash -n` sobre los cuatro harnesses + las cuatro tareas mise: OK. Sin runner
determinista para prosa (excepción declarada en el plan: cambio de
docs/mensajería).
