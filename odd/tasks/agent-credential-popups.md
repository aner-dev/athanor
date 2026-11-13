# agent-credential-popups: un solo pop-up diario + lookups automáticos

Diseño objetivo: el ÚNICO pop-up KeePassXC es `openbao root token`, una vez por día (hijo con TTL 6h cacheado); todos los demás tokens (`gh`, `gt`, registry) salen de OpenBao automáticamente, sin pop-up por comando.

Worktree: `/home/aner/workspaces/homelab.fix-agent-credential-popups`, rama `fix/agent-credential-popups` desde `forgejo/main` (slug validado contra branch-worktree-naming.md: tipo cerrado, 23 chars, hyphens only).

## Specs

- S1: "el UNICO pop-up de keepassxc tiene que ser 1 solo: el 'openbao root token', y suceder 1 sola vez en el dia, 1 solo openbao root token allow pop-up debe durar 6 horas para todos los lookup de los agentes."
- S2: "'gh' tokens NO deben demandar un keepassxc pop-up, que los agentes tienen que hacer lookup en openbao del payload automaticamente y listo."
- S3: "lo mismo con TODOS los 'forgejo PAT' tokens de keepassxc."
- S4: "me esta pidiendo un keepassxc pop-up por CADA COMANDO! investiga porque esto NO esta siendo implementado correctamente, mechanics!"
- S5: "implementa TODO lo optimo, si es mejor primero diagnostica y recolectar informacion, hacelo, segui el orden optimo. Pero con el objetivo final de ejecutar el 100% de la posible implementacioin y fix/refine"
- S6: "investiga para crear el fix de esto." (read-only primero, implementar después)

## Tasks

- [x] T0 (S4,S6) — recon pre-impl (read-only, delegado) — route: delegated (explorer mweyn5v8) — commit: n/a
- [x] T1 (S1,S4) — B: bao-auth fallback ruidoso + `KEEPASSXC_REQUIRE_MACHINE_DB=1` — route: delegated (writer mweyy26r) — commit: pendiente (slice 1). Evidencia: suite nueva 92 asserts RED(69/23)→GREEN(92/0); shellcheck 0 warnings; differential happy-path stdout/stderr idénticos.
- [x] T2 (S2,S3,S4) — C: skills/wrappers batching + `gt auth status` fuera del camino agente — route: delegated (writer mwez4wzz) — commit: pendiente (slice 1). Evidencia: wrapper suite 28/0→37/0; cero invocaciones ejecutables de `auth status` en scripts/; skill sin pasos agente hacia él. Stale conocido fuera de superficie: gt-harness.sh:38,231,250 (doctor como enumeración), refuse_persisted_auth deja pasar `auth status` explícito, docs (host-credential-standard:117, gt-agent-skills, AGENTS:159, gt-doctor:13).
- [ ] T3 (S1,S2,S3) — A: session cache 6h (`bao-session.sh` + policy tofu + doctrina + ADR) — route: delegated (writer; script+tofu+docs, una unidad) — commit: pendiente (partir en T3a/T3b si excede slice)
- [ ] T4 (S1-S5) — verificación independiente + gates offline; e2e live solo con pop-up autorizado — route: delegated (verify) — commit: n/a

TDD: mode=repo-convention (T0: sin runner agregado; convención per-file `tests/scripts/test-*.sh` invocados `mise exec -- bash tests/scripts/test-X.sh`; el de provisioning NO está cableado en CI). T3 agrega `tests/scripts/test-bao-session.sh` con RED observado antes del script. Source: tests/scripts/test-gt-forgejo-wrapper.sh:4-5. Donde no hay test expresable, checks funcionales ordinarios + differential probes en harnesses compartidos.
Delivery: forecast ~500-700 líneas → supera 400 → estrategia ask-on-risk: preguntar chain strategy antes del primer commit de este lane. Slice previsto: B+C un commit, A otro (o dos si excede), docs con su comportamiento.
Risk: item 2 (seguridad: auth/credenciales/tokens; hijo cacheado en disco 0600 = nueva superficie credential-at-rest) → verificador independiente obligatorio (T4). E2e live requiere un pop-up autorizado del humano; si lo declina, cierre Needs-your-decision con prueba faltante.
Restricciones ADR (T0): ADR-111 D4 rechaza tokens efímeros por sesión (reconciliación explícita, no silencio); ADR-115 §4 prohíbe creación especulativa, §5 prohíbe `~/.vault-token`, §7 deja host plane fuera de scope (ADR-112 es la salida que el ADR de T3 debe nombrar).

## Log

- L1 (request original verbatim): "para, tengo otra request. le pedi a un agente que revise github, y habia ejecutado en otro worktree que 'gh' tokens NO deben demandar un keepassxc pop-up, que los agentes tienen que hacer lookup en openbao del payload automaticamente y listo. Pero me esta pidiendo un keepassxc pop-up por CADA COMANDO! investiga para crear el fix de esto. lo mismo con TODOS los 'forgejo PAT' tokens de keepassxc. el UNICO pop-up de keepassxc tiene que ser 1 solo: el 'openbao root token', y suceder 1 sola vez en el dia, 1 solo openbao root token allow pop-up debe durar 6 horas para todos los lookup de los agentes. investiga porque esto NO esta siendo implementado correctamente, mechanics!"
- L2 (alcance verbatim): "implementa TODO lo optimo, si es mejor primero diagnostica y recolectar informacion, hacelo, segui el orden optimo. Pero con el objetivo final de ejecutar el 100% de la posible implementacioin y fix/refine"
- L3 (contexto previo): track `openbao-agent-access` (PR #424 merged 2026-11-12) eliminó pop-ups del keyring para `gh` en sí (harness agent-first, rotación root); memoria Engram ids 1660/1665/1668/1669. Lo que nunca se implementó: session cache 6h (cero `token create`/caché en repo, confirmado por grep parent 2026-11-13) y la doctrina §4 prohíbe persistir.
- L4 (diagnóstico host parent 2026-11-13, pasivo, nombres solo): tooling + `machine.kdbx` (2311B) + `machine.keyx` (32B) existen 0600 del 12-nov; entry `openbao root token` registrada presente el 12-nov (fix-openbao-keepassxc-followup.md:33), conteo no medido.
- L5 (T0 explorer mweyn5v8): slug `fix/agent-credential-popups` válido; policy reader de host-plane inexistente (greenfield en `tofu/openbao/base/policies.tf`); roles/TTL existentes en auth_kubernetes/auth_jwt_oidc; sin runner agregado de tests; `gh-harness` SIN gate de BAO_TOKEN (difiere de los otros 4); sexta superficie `contract-ceremony.sh:319-320`; `gt-core` contradicción en L110/L126-128/L40 vs prohibición L58-64; `gt-forgejo.sh:124` ejecuta el `auth status` prohibido; host-standard líneas a enmendar: §4 L79/L81-85/L86-87, §6 L131-140/L148-152/L154-158, §7 L176-179.
- L6 (spot check parent 2026-11-13, H2 CONFIRMADO): `keepassxc-cli ls --key-file machine.keyx machine.kdbx </dev/null` → pide password + `Invalid credentials (HMAC mismatch)` + warning de keyfile viejo. El keyfile solo NO abre la DB → el camino zero-dialog de `bao-auth:26` falla siempre → `|| true` lo traga → cae a `secret-tool` → un pop-up por comando. T1 debe diagnosticar en voz alta; la provisión (DB sin password o keyfile vigente) es lane humano en ~/sysadmin.
- L7 (cadena votada): feature-branch-chain, 2 PRs — slice 1: B+C (bao-auth ruidoso + skills/wrapper); slice 2: A (session cache + tofu + ADR). Estrategia registrada antes del primer commit del lane.
- L8 (upstream KeePassXC, verificado 2026-11-13 por web + PR #13610): (a) `keepassxc-cli` JAMÁS reusará el unlock del GUI (issue #10238, abierto) — cada invocación necesita password/keyfile; no filear nada, ya existe. (b) Secret Service: la autorización vive lo que la conexión D-Bus; `secret-tool` = proceso fresco = Allow por cada comando, salvo `confirmAccessItem` off. El remember-para-fresh-process es el PR #13610 de Aetf (open draft, cierra #6458; incluye propuesta de remember temporario `hh:mm:ss` en RAM) — el lugar para empujar es testear/comentar ahí, no abrir otro issue. (c) Conclusión Q2: el intent (1 unlock/día → 6h lookups) NO tiene limitación mecánica; dos vías válidas: vía A (hijo OpenBao 6h, server-side TTL, elegida slice 2) y vía K (GUI unlocked + Secret Service sin confirm o con remember futuro — cero cambios de repo, pero trust al desktop session y DB abierta todo el día).
