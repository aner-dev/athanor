# host-dns-deadlock-recall — el host no debe depender de un ClusterIP para DNS

Status: Active. Date: 2026-11-14.
Branch: `docs/host-dns-deadlock-recall` (base `forgejo/main`).
Lane: docs-only, sin validación k3d (no toca manifests de cluster).
Delivery: single-PR.

## Specs

- S1: documentar el outage 2026-11-14 (todo `Unknown`, `FailedCreatePodSandBox pause:3.6`, `resolv.conf → 10.43.174.174`) como deadlock host→ClusterIP, no como regresión del CCNP.
- S2: dejar preguntas de active recall que permitan re-derivar la causa sin releer el incidente.
- S3: registrar future operations: fallback upstream permanente, mirrors antes que DaemonSet hostNetwork, nota Artix/OpenRC en `sysadmin/docs/guides/arch-systemd-deployments.md §6`.

## Tasks

- [x] T1 (S1-S2): `docs/til/2026-11-14-host-dns-deadlock-recall.md` — ficha con evidencia, diagrama y preguntas.
- [x] T2 (S3): commit firmado, push a `forgejo`, PR `type:docs` con sufijo `[docs/host-dns-deadlock-recall]`.

## Log

- L1: pedido verbatim del humano 2026-11-14: "ok, este issue es muy interesante, y necesito tener todo el contexto suficiente de el para re-racionalizarlo en el futuro cuando haga active recall y lo repase para aprender. crea esa documentacion en OTRO worktree de docs/ y crea el PR".
- L2: base `forgejo/main = feb652f7` (fetch 2026-11-14). PR #461 (`fix/ccnp-dns-clusterip-lane`) ya mergeado como `c5df5f20` — no es la causa.
- L3: commit `851ccdea` (firmado G + Signed-off-by), base-integrity PASS contra `feb652f7`, push `forgejo docs/host-dns-deadlock-recall`, PR #476 https://forgejo.athanor.local/forgejo_admin/athanor/pulls/476.
