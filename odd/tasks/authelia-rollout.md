# Authelia full rollout — every browser UI behind one login

Status: Active. Base: `forgejo/main` (57441b99). Branch: `feat/authelia`.
Parent tracks: engine (#393) → boot fix (#421) → route fix (#423) → pilot 3 UIs (#425) → 302 redirect (#427). Portal 200, pilot 302s verified live.

## Specs

- S1: un solo login en `auth.athanor.local` abre TODAS las UIs de browser (hubble, flux, vmui ya; resto en este lane).
- S2: fallback nativo donde exista; break-glass = revert route-scoped; `openbao`, `ntfy`, `registry`, L4/SSH, sitios públicos: EXCLUIDOS por ADR-119 §7, no se re-litiga.
- S3: OIDC nativo donde la app lo hable (Grafana, Forgejo); forward-auth edge para el resto.
- S5: fail-closed siempre; sin `failOpen` en ningún lado.

## Phases

- [x] Fase 1 — Reset de credenciales. Login real verificado por el humano 2026-11-13 (hubble → portal → adentro). Incidente `kv put` destructivo en el camino, recuperado (v5 whole, audit 0 errores).
- [ ] Fase 2 — OIDC nativo: Grafana + Forgejo. Restaura `identity_providers.oidc` CON los primeros clients (reversión deliberada del fix #421); client_secrets en OpenBao vía broker; config lado app (`GF_AUTH_GENERIC_OAUTH`, `[oauth2]` Forgejo); logins nativos quedan. Ruta forgejo-http: carve-out `*.git/info/refs`, `git-upload-pack`, `git-receive-pack` (git-over-HTTPS sigue con tokens).
- [ ] Fase 3 — Read-only restantes, una por una con auditoría machine-client (grep hostname en `scripts/` + skills; carve-out o filtro pleno): `vmagent`, `blocky`, `longhorn`, `rustfs`. (`headplane` se decide en la fase: tiene redirect + sesión propia.)
- [ ] Fase 4 — Arr/media (`prowlarr`, `qui`): auditar si *arr habla a `qui.athanor.local/api` directo.
- [ ] T5 — Login real humano + drill break-glass con timings (sesión con humano).

## Receta por ruta (probada 3×)

Filtro ExternalAuth + `from` en grant + catch-all existente + L2/L3 + matriz viva (302 anónimo / 200 logueado / 200 API máquina). Commits por UI. PRs chicos. Merge humano.

## Fase 1 — ceremonia de reset (ONGING)

Estado: el humano generó password+hash con `--random` y los pegó en el chat → SE CONSIDERAN EXPUESTOS (historial shell `~/.zsh_history`, scrollback, transcript). Debe regenerar AMBOS. El digest solo no es sensible (es el verificador); el password sí.

Pasos para el humano (el digest NUEVO ya fue recibido 2026-11-13; el par `--random` viejo queda revocado por reemplazo):
1. Higiene del par quemado: `history -d <n>` + quitar la línea de `~/.zsh_history` + limpiar scrollback. La entrada KeePassXC ya guarda el password nuevo (ese sí vale).
2. Crear `/tmp/authelia-users.yml` con este contenido exacto, pegando el digest NUEVO donde indica (tu terminal lo tiene; jamás pasó por el repo):

```yaml
users:
  authelia:
    displayname: "Aner"
    password: "<PEGAR-DIGEST-NUEVO-AQUI>"
    email: "dev-aner@proton.me"
```

(displayname/email ajustables; reemplazo total: el username desconocido de T9b desaparece, era inutilizable.)
3. LECCIÓN 2026-11-13 (incidente real, recuperado): `bao kv put` directo NO es aditivo — un put con una sola property BORRA las demás del record (pasó: v4 dejó solo `users_database_yml`, audit cantó 5 `live-missing-property`). Converge sí es aditivo, pero `human-ceremony` muere en converge por diseño. El flujo correcto para human-ceremony es: leer las properties vivas al shell, re-escribir el record COMPLETO (viejas + nueva) en un solo put, verificar, y recién entonces shred. Nunca un put parcial.
4. En UN shell (el token muere con el shell): `eval "$(mise run bao:auth)"` (pop-up KeePassXC) y exportar el valor:

```zsh
AUTHELIA_USERS_DB="$(cat /tmp/authelia-users.yml)"
```

(OJO zsh: nada de `read -p`; sustitución directa, sin prompts. Si converge espera otro nombre de variable, `mise run bao:converge --help` lo dice — usá ese y avisame para corregir el doc.)
5. Aplicar valor + converger (misma shell del paso 4). Si el put es parcial, ROTO (ver lección arriba) — el record se reescribe entero con las 6 properties (5 vivas leídas al shell + `users_database_yml` nuevo):

```zsh
mise run bao:converge --rotate-external --rotate k8s/authelia/authelia.users_database_yml
mise run bao:audit --live
```

(Property `users_database_yml` tomada del ExternalSecret; si converge rehúsa o la llama de otra forma, pegame el error SIN valores y lo ajusto contra `secrets/contract.yaml`, que vos sí podés leer.)
6. `shred -u /tmp/authelia-users.yml` + limpiar scrollback. Verificación del agente: timestamp de sync del ES + vos probás el login real (T5 adelantado para Fase 1).

## Log

- L1 (2026-11-13): el humano pide rollout total + plan para sesión fresca en `feat/authelia`; reporta `user:authelia | pass:authelia` que no funcionan y sospecha que un agente creó otros. Diagnóstico con logs: `user not found` para input `authelia` (11:40 UTC) — el archivo aplicado en T9b trae otro username; agentes nunca tuvieron plaintext (solo placeholders). Password+hash `--random` pegados en chat → quemados, regenerados (digest nuevo recibido, par viejo revocado por reemplazo).
- L3 (2026-11-13): Fase 1 CERRADA — login real OK en `hubble.athanor.local` (redirect → portal → sesión válida). Handoff a sesión fresca para Fases 2–4 + T5.
- L2 (2026-11-13): humano autoriza activar OIDC (Fase 2): stanza `oidc` con los primeros clients = Grafana + Forgejo (namespaces ya cubiertos por el grant). Hash interactivo requiere TTY: `podman run -it ... generate argon2` (sin `-it` falla con 'must either use an interactive terminal'). Fase 1 (digest nuevo) sigue bloqueando la verificación de todo lo demás.
