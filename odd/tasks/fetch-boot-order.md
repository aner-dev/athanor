# feat/fetch-boot-order — boot-order + deterministic DNS for the fetch stack

Reboot must never need an agent session again: OpenRC orders the stack after
`tailscaled`, and both containers pin boot-independent DNS. Root cause proven
2026-11-10: containers started 08:53:15.5, tailscaled 08:53:16 → pasta captured
pre-Tailscale resolvers → 10s in-container DNS → CRW 500s (SearXNG tolerated it).

## Specs (operator's words, verbatim)

- S1: "que hay que hacer para mejorar el rojo automaticamente? debemos generar un script at startup? o cambiar el orden de ejecucion? ya que no quiero tener que abrir una gentle-shell sesion para que un agente repita todos los dias el fix que acabas de hacer. planea el fix long-term"
- S2: "hace todos esos cabmios vos, te lo permito autorizo y ordeno" — full authorization: order change + DNS pinning + container recreates + coordinated reboot test.

## Decision (from the plan, accepted)

- Order over patch-scripts: `need localmount net-online tailscaled` + `after k3s` in `openrc/fetch-stack`. Rejected: startup-gate scripts (moving parts), auto-restart watchers (report-only skill, flapping), doing nothing (daily agent sessions forever).
- Deterministic DNS: `DNS=1.1.1.1` + `DNS=100.100.100.100` in both quadlets; recreate both containers with `--dns` flags. blocky deliberately skipped (boot-ordered itself — would trade one race for another; ad-filtering can break page loads).

## Constraints

- Workstation lane only. Brief search outage during container recreates (sequential, verified after each).
- Secrets: names only. Commits `git commit -S -s`, Conventional Commits, no AI trailer. Branch `feat/fetch-boot-order`, base `forgejo/main`.
- Reboot itself stays human-executed (kills this agent runtime + cluster workloads); post-boot verification is mine on their signal.
- Route: inline (single module, all files authored in-session, ≤2 areas; writer refused twice before — no delegation attempted).

## Tasks

- [x] T1 (S1+S2): `depend()` order + `DNS=` in both quadlets + README (DNS rationale, recreate flags, post-merge cron note stands) — DONE. `need localmount net-online tailscaled` + `after k3s`; DNS=1.1.1.1 + 100.100.100.100 (blocky skipped: boot-ordered too).
- [x] T2 (S2): recreate `searxng` + `crw` with `--dns` flags (stop/rm/run sequentially), verify DNS <1s + smoke green + live `fetch.sh` — DONE. DNS 10s→0.09s in both; search 200/46, scrape 200/success:true; smoke SMOKE GREEN exit 0; shellcheck clean.
- [ ] T3: commit + base integrity + push + PR (gt flow, `type:feature`).
- [ ] T4: coordinate reboot window (human reboots), then verify: service `started`, DNS fast, scrape 200, first probe log.

## Log

L1: 2026-11-10 — operator asked for the long-term plan (S1), approved plan, then ordered full execution (S2, verbatim with typos preserved). Worktree `feat/fetch-boot-order` via `wt switch --create feat/fetch-boot-order --base forgejo/main`. Prior art: PRs #354 (stack setup), #355 (fetch CLI), #358 (metrics), #359 (probe+observability doc).
