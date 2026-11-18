# Handoff T2 — verificación por efecto (probes read-only)

- `dig @192.168.100.242 bao.athanor.local` → `192.168.100.241`.
- `TCP 192.168.100.241:443` open.
- `curl -sS https://bao.athanor.local/v1/sys/health` → `200` sin `-k` (CA workstation OK): `{"initialized":true,"sealed":false,"standby":false,"version":"2.6.2","cluster_name":"vault-cluster-f44b1573"}`.
- `BAO_ADDR=https://bao.athanor.local bao status` → `Sealed false`, `HA Enabled true`, sin forward levantado.
- `HEAD` inicial `503` luego `200` (flap Envoy documentado, no bloquea; `x-envoy-upstream-service-time: 7131` en la primera muestra).
- `hubble.athanor.local` → `.241` pero UI `503` (fuera de alcance; relay se queda efímero).
- No se imprimieron secretos, no se fetcheó root token, no se mutó el cluster.
