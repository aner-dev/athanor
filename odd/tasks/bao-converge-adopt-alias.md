# ODD: bao-converge adopt-alias — migrar spelling sin forzar rotación

**Route:** feature estrecha en worktree dedicado — branch `feat/bao-converge-adopt-alias`, base `forgejo/main @ 9fb9af0d`, worktree `~/workspaces/homelab.feat-bao-converge-adopt-alias` (creado por el humano, verificado limpio en base). Cero overlap con `fix/openbao-transit` (cirugía live, TDD disabled) ni con paraguas generales: esto es lógica de repo con TDD enabled y verificación offline. El plan es el commit #1 de la rama (pendiente de orden explícita de commit).
**Authorized by:** usuario 2026-10-21 (Q1 "Ambos: contrato declara, flag override"; Q2 "preservemos OLD como info, autorizo esa."; Q3 delegada al orquestador; Q4 "Enmienda a ADR-088 + convención"). Ningún privilegio nuevo — solo el writer path ya existente de `mise run`.
**TDD:** enabled para la lógica de converge/audit (fixture-driven, sin cluster ni valores de secretos): `tests/secrets/fixtures/` + runner `bash tests/secrets/run.sh`. Disabled para ADR/docs (ordinary checks: `kustomize build` donde aplique, `check-adr.sh`, `validate-changed.sh`).
**Delivery strategy:** un solo PR contra `forgejo/main` (forecast < 400 authored lines: converge + audit + tests + ADR corto + convención + runbook). Sin slices.

## Problem

El payload contract cambió el spelling de propiedades existentes y marcó el nombre nuevo como `external:` sin proveer migración. Converge es additive-only: nunca renombra, nunca borra. Migrar un spelling fuerza hoy una **rotación**, y la única alternativa (leer el valor viejo) está prohibida por la doctrina del repo. Evidencia viva de esta sesión: path `k8s/cert-manager/desec` con `api-token` (OLD, len=40) + `api_token` (NEW, len=28) coexistiendo, y `k8s/forgejo-runner/forgejo-runner` con `RUNNER_UUID`/`RUNNER_TOKEN` (OLD) vs `runner_uuid`/`runner_token` (NEW). El próximo rename repite el dolor.

## Specs

- S1 (Q1, verbatim usuario): "Ambos: contrato declara, flag override" — el contrato declara `generator: adopt:<OLD>` como default auditable en git; el flag `--adopt-alias OLD=NEW` sirve como override puntual sin cambiar el contrato.
- S2 (Q2, verbatim usuario): "preservemos OLD como info, autorizo esa." — OLD se preserva siempre como live-extra INFO; converge nunca borra OLD (additive-only intacto); el audit reporta el par migrado como INFO, nunca RED.
- S3 (Q3, mecánica delegada al orquestador): si NEW y OLD existen a la vez, NEW gana, no-op sin rotación — sobrescribir NEW con OLD sería un rollback silencioso.
- S4 (Q4, verbatim usuario): "Enmienda a ADR-088 + convención" — ADR nuevo corto que enmienda ADR-088 (vocabulario `generator` + semántica de rotación) y actualiza `docs/conventions/external-secrets-contract.md`; sin tocar topología Raft/unseal ni el resto de ADR-088.
- S5 (pares que motivan, verificados live solo nombres/longitudes): `api-token`→`api_token`, `RUNNER_UUID`→`runner_uuid`, `RUNNER_TOKEN`→`runner_token`. S1–S3 deben cubrir estos tres sin exigir env var y sin leer valores fuera de OpenBao.
- S6 (checks): `bash -n` en scripts tocados, `bash tests/secrets/run.sh` en verde (incluye 1 test RED-por-regla: adopt copia OLD→NEW sin env var; 1 test de no-regresión: NEW/OLD ausentes mantienen el `external:` actual), `bash mise/tasks/cluster/bao-audit` offline, `scripts/validate-changed.sh`, `scripts/check-base-integrity.sh --base forgejo/main --all`.

## Scope

- `mise/tasks/cluster/bao-converge` (S1: `adopt:<OLD>` + flag `--adopt-alias`, S3: precedencia NEW) + `mise/tasks/cluster/bao-audit` (S2: INFO en vez de RED) + `tests/secrets/**` (S6).
- `docs/adr/089-*.md` (S4, número siguiente libre) + `docs/conventions/external-secrets-contract.md` (una sección) + runbook corto de la ceremonia de adopción (hereda el skeleton de `odd/tasks/mise-runner-seed-hygiene.md`).
- Impacto global ya censado (read-only, diff de nombres vs `forgejo/main`): `feat/desec-io` toca `desec-webhook/external-secret.yaml` (debe reconciliar con el nuevo ADR antes de mergear); `feat/victoriametrics` toca 4 ES de observabilidad (revisar, no bloquea); `fix/openbao-transit` toca `external-secret-rustfs-copy.yaml` (tangencial, fuera de scope); `feat/gh-cli-harness`, `ideas`, `meta` tocan solo copias del plan (sin impacto material).

## Non-goals

- Sin lecturas ni impresiones de valores de secretos (nombres y longitudes solamente); sin leer `.sops.yaml`/`.teller.yaml`/`*secret*`.
- Sin borrar OLD jamás; sin rediseño de OpenBao/Raft/unseal; sin `wt switch/merge/remove` ni `git worktree` (human-only); sin push a mirrors (forgejo es canónico).
- Sin reusar `fix/openbao-transit` como vehículo (scope distinto, base rota, verificación live vs offline).

## Tasks

- [ ] T1 censo de impacto read-only (S5) — route inline — hecho en sesión previa, evidencia arriba; sin commit.
- [ ] T2 ADR enmienda + sección de convención (S4) — route inline (2 archivos chicos; sin subagentes por P-08, fallback registrado) — commit `docs(adr): adopt-alias migration without rotation`.
- [ ] T3 converge `generator: adopt:<OLD>` + fixtures/tests (S1,S3,S5,S6) — route inline, TDD: RED (adopt sin env var) → GREEN → refactor — commit `feat(converge): adopt-alias migration without rotation`.
- [ ] T4 flag `--adopt-alias OLD=NEW` override (S1,S6) — route inline, TDD — commit `feat(converge): adopt-alias CLI override`.
- [ ] T5 audit INFO + runbook (S2) — route inline — commit `docs(secrets): adopt-alias audit INFO and runbook`.
- [ ] T6 verificación final (S6) — route inline: `run.sh`, `validate-changed.sh`, `check-base-integrity.sh --base forgejo/main --all` — sin commit propio, evidencia en el Log.

## Log

- L1 (pedido original, verbatim): "si, de acuerdo, creemos ese feat/. PERO, supongo que primero YO tendría que responder las decisiones de estandar, analizar como afectan globalmente a todos los worktrees (quiza un worktree en ejecucion va a violar el nuevo ADR y estandares provocando un fallo futuro) y recien ahí crear el ODD."
- L2 (decisiones estándar, verbatim donde son del usuario): Q1 "Ambos: contrato declara, flag override" (usuario); Q2 "preservemos OLD como info, autorizo esa." (usuario); Q3 NEW-gana/no-op (orquestador por delegación: "decidilo vos, las mecanicas granulares son tu responsabilidad"); Q4 "Enmienda a ADR-088 + convención" (usuario). Secuencia acordada: decisiones + impacto read-only primero, ODD después.
- L3 (impacto, 2026-10-21): `feat/bao-converge-adopt-alias @ 9fb9af0d` limpio en base; `tests/secrets/{run,converge,audit}.sh` + `fixtures/` presentes; censo de worktrees en Scope.
