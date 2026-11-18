# fix/nominatim-caps — capabilities para el init de Nominatim

Status: Active
Lane: ~/workspaces/homelab.fix-nominatim-caps — branch fix/nominatim-caps off forgejo/main

## Specs

S1 — Post-merge #649: pod `nominatim` en CrashLoopBackOff. Log: `sed: couldn't open temporary file /etc/postgresql/16/main/conf.d/sed*: Permission denied` y `useradd: failure while writing changes to /etc/shadow`.
S2 — Causa: `capabilities: drop: [ALL]` deja a root sin `CHOWN`/`DAC_OVERRIDE`; el image necesita escribir `/etc/postgresql`, `/etc/shadow` y hacer `chown` del volumen. PSS `baseline` nunca exigió dropear caps — fue una decisión mía copiada del molde hardened.
S3 — Fix: mantener el set de capabilities por defecto y conservar `allowPrivilegeEscalation: false`.

## Tasks

- T1 [x] SecurityContext corregido con la razón medida
- T2 [ ] Gates + push + PR + merge + verificar import real

## Log

L1 — 2026-11-18: lección — un molde hardened (`drop: ALL`) no es portable a una imagen que corre un Postgres embebido como root.
