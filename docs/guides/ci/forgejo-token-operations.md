# Forgejo token operations reference

Date: 2026-11-01. ODD `renovate-bot-integration` T8 (nace del punto 4 de la
sesión: qué path usa cada operación). Responde las 5 preguntas de la
acceptance (beneficios, worth-it, recursos, operación humana, harness
agéntico) con la matriz medida y el changelog `tea`→`gt`.

## Matriz login × scope (medida, no declarada)

Fuente: `scripts/gt-check-scopes.manifest` (fail closed: listado = granted,
no listado = denegado) + `forgejo-token-lifecycle.md:29-37`.

| account | user | repo | issue op | read:user | read:repository | read:issue | writes |
|---|---|---|---|---|---|---|---|
| `forgejo_admin` | admin svc | all | CI/agent default + wrapper default | M granted | M granted | M granted | `write:repository` M granted (2026-10-29, PR #200); `read:package` M granted (2026-10-30); otros writes ? sin probar |
| `renovate-bot` | — (cuenta por crear, no-admin) | `forgejo_admin/athanor` (restricción a verificar vs 17) | futuro bot horário | — | objetivo | objetivo | objetivo `write:repository`+`write:issue`, sin probar |

Medido 2026-10-30 (R en issue/pr/labels/release/api/package + pr checks);
re-medido 2026-11-01 reads OK (server 17.0.1). Leyenda: R = probe GET vía
`scripts/gt-forgejo.sh api` (seguro); un write se anota solo tras una
operación real con fecha — probar un write muta, así que los writes no se
"prueban en seco".

## Qué path usa cada operación

Dos paths, sin tercero (`forgejo-token-lifecycle.md`):

- **(a) Humano con password vía API** (default para scopes nuevos):
  `POST /users/:name/tokens` con Basic auth **de password** — un token como
  password es rechazado por diseño (privilege-escalation block). El agente
  nunca puede mintear por este path: recibe solo el valor como env var de
  sesión. Uso: rotación 90 d de `renovate-bot` (T5), cualquier scope fuera
  de la matriz pre-aprobada.
- **(b) Mint server-side acotado** (fase discovery, con sunset): `kubectl
  exec -n forgejo deploy/forgejo-forgejo -- forgejo admin user
  generate-access-token -u <user> -t <name> --scopes "<allowlist>" --raw`.
  Solo dentro de la matriz pre-aprobada (`read:repository`, `read:issue`,
  `write:issue`); `write:repository` está explícitamente excluido (push con
  identidad admin es demasiado blast radius para mint desatendido). El
  `renovate-bot` necesita exactamente ese scope → cae fuera de (b):
  orden humana explícita o nada.

Regla operativa: si la operación muta código o settings
(`write:repository`) → path (a) humano. Si es `write:issue` (labels,
comments) dentro de discovery → (b) con audit. Todo lo demás read →
credencial existente, sin mint.

## Changelog `tea` → `gt` (qué cambió para las operaciones con token)

- `tea` retirado; CLI vigente `gt` 0.2.0 (`gitea-cli`, `gitea.com/gitea/cli`)
  — pedido upstream (`gitea/tea#1149` → respuesta: tea ya no es oficial).
- Migración completa en `odd/tasks/gt-migration.md` (T0–T3, T5): wrapper
  `scripts/gt-forgejo.sh` (inyecta `--host/--user/-R`), skills
  `tea-core`/`tea-pr-workflow` → `gt`, `fj-ex` retenido (logs/rerun
  Actions), podman/flux para OCI.
- Auth env-only verificada (S4): `GITEA_TOKEN` + `GITEA_CLI_HOST`
  reemplazan login persistido — resuelve `gitea/tea#1149`; el token viaja
  como env var de sesión, nunca a disco.
- Gap conocido S3 (`gitea/cli#53`): `run`/`workflow` nativos 404ean
  (`actions/workflows` no existe en Forgejo 15); **sigue reproduciendo en
  17** (re-probe `bf1e1356`). Logs/rerun van por `fj-ex`, no por `gt`.
- `gt auth status` sin `--verify` NO es health check — usar
  `scripts/gt-forgejo.sh doctor`. `gt auth token` prohibido (imprime).
  Refrescar login exige `--yes`. `read:package` con fail-fast explícito.

## Las 5 preguntas (acceptance T8)

1. **Beneficios**: una referencia única matriz+paths+changelog evita
   re-descubrir por qué un mint falla (password-vs-token, scope faltante,
   S3) en cada sesión.
2. **Worth-it**: sí — condensa `gt-migration.md` + manifest + lifecycle en
   una página operativa; el costo era repetir probes vivos por duda.
3. **Recursos**: cero runtime (doc). Su mantenimiento: re-medir la matriz
   en cada upgrade de server (como el 15→17) y anotar writes con fecha.
4. **Operación humana**: path (a) para rotaciones y scopes nuevos;
   `bao:converge` + `bao:audit --live`; verificar restricción
   `repositories` por efecto, nunca por valor.
5. **Harness agéntico**: skill `renovate` (never-mint-token) + skill
   `bao-operator` (lecturas vivas) + wrapper `gt-forgejo.sh`
   (fail-fast de scopes). El agente reporta expiración, no mintea.
