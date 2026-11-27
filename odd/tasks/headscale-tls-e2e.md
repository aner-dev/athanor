# Tailnet control plane — TLS de extremo a extremo con cert público en headscale (PLANNING)

Status: planning. Este documento define el lane que elimina el split-horizon
`vpn.athanor.fyi` (Envoy en LAN vs túnel afuera) haciendo que headscale sirva
TLS propio con el wildcard público. No hay implementación autorizada acá.

## Specs

- **S1** — "ok, si la opcion 1 es mas limpiá, empecemos a planear ese ODD thorough apra ejecutarlo y setupear esa infrastructure. Estas de acuerdo?"
- **S2** — "HTTP es la most optimal long-term decision? y si es así, no esta currently mal implementada? Ya que supongo que deberia estar able de conectarme a mi headscale VPN server"
- **S3** — "no toques nada del lane teléfono (zeroclaw, ntfy, Termux) ni el cutover VPS (parkeado)."
- **S4** — "Nada de force-push ni reset; un writer en el cluster; pushes a forgejo con su autorización."
- **S5** — Gate observado 2026-11-22: app en LAN con `vpn.athanor.fyi` hace spinner infinito; cero `machine/register` en servidor; `.244` (HTTP plano) responde 200.
- **S6** — Decisiones del lane anterior que este plan hereda: Fase 1 cerrada (PR #727, cloudflared → headscale:8080 directo); Fase 2 cerrada (PR #735, DERP público); PR #740 documentó el enroll; PR de corrección `.244` en curso.

## Diagnóstico (por qué la Opción 1)

Hoy un solo nombre resuelve a dos tecnologías incompatibles:

| Red | Resolución | Destino | TS2021 |
| --- | --- | --- | --- |
| LAN | Blocky → `192.168.100.240` | Envoy L7 | NO — spinner |
| Off-LAN | CF edge → túnel → `headscale:8080` | HTTP plano | SÍ — gate 200 |

HTTP plano **detrás de un borde TLS** es correcto; el defecto es que el nombre
público se publica también en LAN apuntando al Envoy. La solución limpia es
mover la terminación TLS a headscale con un cert público y servir el mismo
`https://vpn.athanor.fyi` en ambos lados, sin Envoy y sin dos URLs.

## Tasks

| ID | S# | Route | Commit (planificado) |
| --- | --- | --- | --- |
| T1 | S1,S2,S3,S4 | ADR-053/055 vía skill `adr-author`: decidir lugar de terminación TLS y registro en `docs/adr/INDEX.md` | `docs(adr): terminate tailnet TLS at headscale` |
| T2 | S5 | Contrato ESO para wildcard en `headscale-system` vía skill `secret-contract-proposal` (propuesta al humano; el agente NO escribe el contrato) | `docs(secrets): propose wildcard cert contract for headscale` |
| T3 | S1,S2 | Manifiestos: `headscale-server.yaml` (`tls_cert_path`/`tls_key_path`), Service TLS, CNP ingress, kustomizations, dashboard route (gate humano) | `feat(headscale): serve public TLS directly` |
| T4 | S3,S4 | Retirar split-horizon de Blocky y el bypass `.244`; actualizar skills `tailscale-enroll`/`headscale-operator` y `docs/guides/tailscale-usage.md` | `docs(tailnet): single URL for LAN and road` |
| T5 | S5,S6 | Gates: L1-L4, L6 en k3d local (si aplica), verificación live: mismo `https://vpn.athanor.fyi` desde LAN y desde hackertarget, `machine/register` del teléfono en ambos | `test(tailnet): one URL, both paths` |
| T6 | S1 | Cierre: L final en este documento + postmortem/TIL si el mecanismo lo amerita | `docs(road): TLS-E2E close` |

## Dependencias y gates humanos

- T2 es **bloqueante** para T3: el wildcard hoy vive en `kube-system` como
  `athanor-public-wildcard-tls`; traerlo a `headscale-system` pasa por
  `secrets/contract.yaml` (path bloqueado para el agente) → decisión del humano.
- T3 cambia el control plane: requiere window, un solo writer en el cluster
  y verificación por efecto (`configtest`, pod Ready, `machine/register`).
- T4 toca Blocky (lane networking, mismo lane) pero **no** el lane teléfono
  ni el VPS parkeado (S3).
- S4 rige todo push: forgejo, sin force-push, sin reset, autorización previa.

## Fuera de alcance

- Re-enroll del teléfono: gate humano en curso, lane anterior.
- VPS/HAProxy L4: parkeado por instrucción explícita (S3).
- DERP: ya resuelto en PR #735; este lane no lo re-toca salvo regresión.

## Log

- **L1** (2026-11-22): "ok, si la opcion 1 es mas limpiá, empecemos a planear ese ODD thorough apra ejecutarlo y setupear esa infrastructure. Estas de acuerdo?"
- **L2** (2026-11-22): verificación read-only — `vpn.athanor.fyi/health` 200 externo; app en LAN con spinner, cero `machine/register` de teléfono en 6h; `headscale-plaintext` `.244 → /health 200`; nodo 5 offline desde 2026-11-02. Confirmado: el gap no es TLS en el túnel sino el split-horizon LAN.
- **L3** (2026-11-22): corrección del skill `tailscale-enroll` commiteada
  (`cc064e2e`) restaurando `.244` como path LAN; el plan hereda ese estado.
