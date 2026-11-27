# fix/radicale-auth — ceremonia ESO + htpasswd + harness defaults

Status: Active
Lane: ~/workspaces/homelab.fix-radicale-auth — branch fix/radicale-auth off forgejo/main

## Specs

S1 — "cual es 'tu-usuario'? debo crearlo ahora? No deberias haber leido el harness del repo y usar 'admin' by default? fijate si hay tal harness, y si NO creemoslo" — no existía; se crea `docs/conventions/app-credential-defaults.md` (admin default, openssl hex 16 a archivo 0600, KeePassXC manual).
S2 — Ceremonia: vault escrito con root (`-- --root`; el child reader `agent-session-reader` da 403 en [c]), probe/put hecho, converge+audit por el lane.
S3 — Incidencia: la primera corrida escribió el contrato en el checkout principal (cwd), no en el lane. Restaurado (`checkout --`) y re-aplicado por el broker en el lane con el mismo diff aprobado.
S4 — Parent tracks: `odd/tasks/decloud-geo-cal.md` (+ adoption + schema + probes).

## Tasks

- T1 [x] Harness app-credential-defaults.md
- T2 [x] Vault: k8s/radicale/radicale.users_file (admin bcrypt)
- T3 [x] Cablear ESO + config htpasswd + mount users
- T4 [ ] Gates + push + PR + merge + verify ESO sync y login DAV

## Log

L1 — 2026-11-18: admin default + hex16 a /tmp 0600 (nunca al transcript), bcrypt via httpd container stdin, root via bao:auth -- --root, incidente cwd documentado arriba.
