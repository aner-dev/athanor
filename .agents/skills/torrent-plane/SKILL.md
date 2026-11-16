---
name: torrent-plane
description: >
  Trigger: gluetun, qbittorrent, kill-switch, port-forward, torrent plane,
  feat/qbittorrent-server. L1 del arr-stack: firewall bloqueante, PF por
  loopback, trampas k8s. Sin MATERIAL secreto.
license: Apache-2.0
---

# Torrent Plane

Scope: homelab repo only. L1 del arr-stack (gluetun + qBit). Kill-switch es iptables (nunca se desactiva); sin VPN = sin internet. No valores.

## Invariants (no redecidir)
- `FIREWALL_INPUT_PORTS` para sidecars k8s; `FIREWALL_OUTBOUND_SUBNETS` sin pisar túnel (mata PF NAT-PMP).
- PF = POST `127.0.0.1:8080/api/v2/app/setPreferences` (`listen_port + interface + random false + upnp false`, `bypass_local_auth`); DOWN resetea `listen_port:0`. `VPN_PORT_FORWARDING_LISTENING_PORTS` prohibido con torrent clients.
- `strategy: Recreate + postStart ip rule del table 51820`; initContainer restartable solo k8s ≥1.29 (PROVISIONAL).
- Handoff por `emptyDir /tmp/gluetun/forwarded_port`; identidad 568 + `fsGroup`; `/data` single PVC Retain montada **entera, sin `subPath`** (ver arr-stack-standards L0): el plano torrent y el library manager escriben en el mismo volume justamente para hardlinkear, y un `subPath` devuelve `EXDEV` en `link(2)` y convierte el import en copia.

## Procedimiento
1. Verificá kill-switch por efecto (sin credencial VPN el pod no tiene egress) antes de cablear *arr.
2. PF solo con `VPN_PORT_FORWARDING=on` (auto) o puerto estático AirVPN manual; re-verificá precio + docs PF antes de comprar.
3. qBit se configura por app en cada *arr (Prowlarr no lo syncea) — no des por hecho grab end-to-end desde L2.
