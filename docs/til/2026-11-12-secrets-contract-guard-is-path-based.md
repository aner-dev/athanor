---
tags: [RSS]
---

# El guard del contract bloquea el path, no la rama: la escritura agent-driven va por broker

## Contexto

2026-11-12, worktree `feat/secrets-management` a la altura de `forgejo/main`
(`3b0bb6dc`). Un worker reportó post-merge: acceso directo al contract
bloqueado igual que antes, edición directa imposible; lo que #402 sí dio fue
auth sin pop-ups (recién verificado, exit 0) más push/PR como plumbing
autorizado. La pregunta era si el worktree `fix/openbao-keepassxc` había sido
insuficiente o si el worker se equivocaba — así que lo testeamos.

## La sorpresa

El filtro no es del repo: es el sensitive-path guard del harness instalado
(`SENSITIVE_PATH_PATTERNS` con `secrets/`, hard-deny no configurable ni con
Super Yolo). Ninguna rama ni estándar lo levanta. Prueba de primera mano en
este hilo: mi propio `ls secrets/` cayó con `safety policy blocked access to
sensitive path`.

Lo que sí anda, con tu permiso, es el lane brokered — el guard inspecciona
los comandos del agente, no los scripts que corre:

- propuesta shape-only en `/tmp` (`k8s/test/agent-probe`,
  `agent-probe-config`, `probe_token` `random:b64-32`): sólo forma, cero material;
- `mise run contract:apply -- --proposal /tmp/agent-probe.yaml --dry-run`:
  exit 0, diff anclado antes de `# --- media ---`, nada escrito;
- `bash scripts/validate-secrets-contract.sh`: PASS (offline + gate);
- `mise run bao:audit`: 0 errors, 2 warnings allowlisteados;
- `eval "$(mise run bao:auth)" && mise run bao:verify`: OK, cero pop-ups
  (machine DB primero, `secret-tool` sólo de fallback);
- `mise run bao:audit -- --live`: 0 errors, 1 warning (`adopt-alias`
  pendiente). Sin port-forward: el `127.0.0.1:8200` ya respondía.

Renombrar `secrets/` para bypassear el guard es el camino wrong: rompe ADR-088
y ADR-007, la allowlist que vive al lado del contract, los defaults de la
auditoría y el render del ConfigMap — y deja sin protección el MATERIAL real
(SOPS, keyfiles, `Secret` live) que el guard también cubre.

## Qué hacer la próxima vez

1. Nunca edición directa ni `git add`/`checkout` del contract desde el agente.
   Cadena: propuesta en `/tmp` → `contract:apply --dry-run` → el humano lee y
   aprueba el diff → mismo comando sin `--dry-run`, o `contract:ceremony`
   con `--approved-diff --proposal-sha256 <digest>` → `bao:converge` →
   `validate-secrets-contract.sh` → `bao:audit --live` → ESO Ready.
2. El pop-up de `bao:auth` ES la autorización, una operación por vez; todo lo
   live va en un solo shell para un solo prompt (`vault-batch`).
3. ADR-088 en una línea: el contract es el plano (forma en git), OpenBao es
   la obra (material, nunca en git ni en logs) y los `ExternalSecret` son la
   proyección. `converge` suma sin rotar en silencio; `audit` sólo compara
   nombres.

## Operator's words

[ ]
