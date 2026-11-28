# TIL: HAProxy en k8s necesita `resolvers` + `init-addr` o un miss de DNS lo mata

**Regla:** todo `server` con hostname en una config de HAProxy corriendo en el
cluster lleva `resolvers <sección>` + `init-addr last,libc,none`. Sin eso, un
hostname que no resuelve al arrancar es **fatal para el worker** (exit 1 →
CrashLoop), no un backend marcado DOWN.

**Detalles que muerden:**

- `nameserver` dentro de `resolvers` solo acepta **IP literal**; un hostname
  (`kube-dns.kube-system.svc.cluster.local`) lo rechaza el parser
  (`'nameserver kube' : invalid address`). Acá: `nameserver kube 10.43.0.10:53`
  (ClusterIP de kube-dns, verificada en `/etc/resolv.conf` del pod y en
  `kubectl -n kube-system get svc kube-dns`).
- El backend conviene en FQDN
  (`headscale.headscale-system.svc.cluster.local`) + `resolve-prefer ipv4`.
- Validación: `haproxy -c -V` con la imagen pineada `haproxy:3.1-alpine`. El
  camino gracioso se prueba solo: con backend irresoluble el parser dice
  `'server ...' : could not resolve address ..., disabling server` y
  `Configuration file is valid`, en vez del fatal
  `Failed to initialize server(s) addr.`
- Para validar sin exponer key material, neutralizar la línea `bind :443 ssl`
  **solo en la copia de test** (el safety-harness bloquea cualquier archivo
  tipo key); la línea real ya estaba probada en vivo (`Loading success`).

**Evidencia:** `apps/headscale/base/haproxy/configmap.yaml`, PR #1099
(`fix/haproxy-dns-restart`); postmortem hermano:
`docs/research/postmortem-2026-11-28-haproxy-dns-crashloop.md`.
