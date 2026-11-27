# T5 handoff — fix-round nits (inline, 2026-11-12)

## Qué cambió (commit 6b0fde17, 3 paths)
- `.agents/skills/pki-rotation/SKILL.md`: break-glass unificado a
  `svc/openbao-openbao` (mismo backend que usa la ruta; eliminado `-active`).
- `.agents/skills/vault-batch/SKILL.md`: el patrón guarda `BAO_ADDR` previo y lo
  restaura al cerrar en vez de `unset` ciego; si no había, queda unset (sin leak).
- `.agents/skills/bao-operator/SKILL.md`: ref de ruta a
  `route-http.yaml:1-30` (el archivo tiene exactamente 30 líneas).

## Verificación por efecto (forward previo matado, 8200 cerrado)
- `dig @192.168.100.242 bao.athanor.local` → `192.168.100.241`; TCP 443 open.
- `GET /v1/sys/health` → `200` sin `-k`, `sealed:false`, `2.6.2` (1 try, sin flap).
- Loopback `127.0.0.1:8200` refused — la ruta responde sin forward, como pide S3.
- `BAO_ADDR=https://bao.athanor.local bao status` → `Sealed false` (un popup auth,
  accessor por prefijo, `unset` + CLEANED al cerrar, cero valores en transcript).
- Scans: cero `openbao-openbao-active`, cero `port-forward is up`, cero unset viejo.
- `git diff --check` limpio; `check-odd-plan.sh` scoped sobre el plan: PASS.
