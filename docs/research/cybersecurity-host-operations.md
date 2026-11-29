# Cybersecurity host operations — PENDING (no tocar el host)

**Estado:** PENDING por decisión del operador 2026-11-16. No ejecutar nada de
esta página hasta autorización explícita. Single-node: cualquier reboot es
outage total.

## Qué queda pendiente

- Nodo en `7.1.9-artix1-2` (vulnerable a CVE-2026-98432, fix en ≥7.2.10/7.3,
  Arch core ya en 7.3.4). Pin vía `IgnorePkg` en host, no en git.
- Puente no aplicado: `net.mptcp.enabled=0`, `net.ipv4.tcp_migrate_req=0`,
  filtro IPv4 con IP options en firewall.
- Retest en guest KVM 7.3.x (única vía permitida) todavía en design-only.
- Ver `docs/research/cve-2026-98432-audit.md §2-3, §8` para el audit completo.

## Al levantar el PENDING (orden)

1. Registrar sysctl mitigación (repo, sin reboot).
2. Retest guest KVM 7.3.x (probe Cilium + marcadores gateway).
3. Si pasa: update host, quitar hold, reboot en ventana, verificar `uname -r`.
4. Cerrar mediciones abiertas (`postmortem-2026-11-06-gateway-mark-clobber.md:232`,
   `gateway-envoy-deep-fix.md:66`).

No livepatch en Artix (no verificado), no backport 7.1.x verificado.
