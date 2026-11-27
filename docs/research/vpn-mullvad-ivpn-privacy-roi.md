# VPN privacy + torrent ROI — research curada 2026-11-11

Fuente confiable declarada: The Hated One (https://www.youtube.com/@TheHatedOne) para privacy/anonymity/philosophy/news. Mirror Engram: `privacy/sources/the-hated-one` (#1602).

## 1. Mullvad got fucked — curada con links

Video: `Mullvad VPN Did A Complete F*CK-UP` — https://www.youtube.com/watch?v=7UmyDGjxO_s (jul-2026, fecha INFERRED por Reddit r/thehatedone 2026-07-10/11; sin transcript, claims del video INFERRED).

VERIFIED por primarias/prensa:

- Donación Daniel Berntsson (co-owner) 5M SEK (~USD 500-519k) a Örebropartiet 2025 = 72% ingreso anual partido, mayor donación privada única Suecia ese año. Vía Flamman 2026-06-27, The Verge https://www.theverge.com/policy/959205, TechRadar 2026-06-29, The Register 2026-07-21.
- Respuesta Mullvad: fue privada, empresa/parent/hermanas no avalaron — https://mullvad.net/en/blog/donation-controversy (2026-07-20).
- Co-CEO Fredrik Strömberg en desacuerdo + refunds a quien se va (vía TechRadar/Register).
- Crisis interna reportada Flamman 2026-06-30.
- Ownership sin cambios: Amagicom AB 100% fundadores, directiva no-vender — https://mullvad.net/en/blog/ownership-and-future-mullvad-vpn (2021-09-16).
- Sin cambio técnico/cripto/breach (VERIFIED por ausencia en prensa/auditorías).
- Tor Project pausa co-branding proactivo — https://blog.torproject.org/on-tor-relationship-with-mullvad/ (2026-10-09).
- Claim "contactos anti-FOSS": OPEN, cero evidencia recuperada.

Veredicto: fail ético/alineamiento, no técnico. Quasi-descarte justificado como valores (mismo lens que `odd/tasks/arr-stack-first-deployment.md:103` Kape=fail). Decir "comprometido" sería falso. ROI operativo cero porque ya era FAIL torrent por PF removido 2023 (`:105`). Mirror: `privacy/vpn/mullvad-controversy` (#1610).

## 2. Doble carril GOOD: IVPN + NYM

Precios IVPN 2026 VERIFIED (cambio planes 2026-05-08, https://www.ivpn.net/en/pricing/): Standard $6/mes $60/año (5 devices), Plus $8/$80, Pro Suite ~$10/$100 (10 devices). Gibraltar, Nick Pestell 100% (dueño también Safing/SPN), Cure53 anual desde 2019 (8va agendada jul-2026 sin publicar = OPEN), P2P solo saliente, BW ilimitado, .conf WG/OVPN sí, apps open source + kill-switch + AntiTracker + multi-hop. PF: NO (removido jun-2023, https://www.ivpn.net/blog/gradual-removal-of-port-forwarding/) → FAIL torrent, PASS diario/celu ($6/mes sin email, cash/Monero).

NYM: $8/mes, $6 semestral, $4 anual tarjeta, ~$2 en $NYM (-50%). Mixnet ~100KB/s + ~75ms mixing (`nym.com/docs/developers/limitations`), cap 2TB/mes diario, sin .conf/OpenVPN (solo AmneziaWG Fast) → sin gluetun/router. P2P ahora permitido explícito (support 2026-10-28, deja stale el "P2P discouraged" de `:106`). Plan 2-años retirado 2026-09-11. Precio checkout y límite devices (10 vs sin límite) OPEN.

Proton lock-in: "we kill based on metadata" NO es Proton, es Michael Hayden ex-NSA/CIA 2014 (https://www.justsecurity.org/10318/). THO critica el ecosistema Proton y rechazó afiliados → recomienda compartimentar, no consolidar. Tuta logs 7 días sin IPs, transparency H1-2026: 215 inventory (28 entregados), 30 realtime (26 por orden alemana) — https://tuta.com/blog/transparency-report. ProtonVPN+TutaMail no reduce retención, reduce linkage. Fricción: doble factura/recovery/2FA. Precios: ProtonVPN $35.88 año1 → $83.88, Tuta ~€3/mes.

## 3. Vendoreo SSOT — estado: NO hecho

- `mirrors/` solo tiene `configs/`, nada de PDFs.
- Hitchhiker's Guide to Online Anonymity SÍ tiene PDF: v1.2.6 2026-10-24 17.8MB SHA `ce3568f3…`, CC BY-SA 4.0, autor Anonymous Planet. Canónica https://anonymousplanet.net/, PDF `github.com/Anon-Planet/thgtoa/releases/tag/v1.2.6`. Citar por anclas, no capítulos. Se citan mutuamente con THO (THGTOA recomienda su video threat modeling).
- Otras SSOT nivel THO: https://www.privacyguides.org/, https://techlore.tech/, https://www.anarsec.guide/, https://www.whonix.org/wiki/Documentation, https://community.torproject.org/.
- Pendiente: vendorear PDFs/docs si se quiere SSOT offline (THGTOA + Privacy Guides criteria + Tor onion setup + Caddy onion howto).

## 4. Caddy + Tor — estado local

Grep VERIFIED: cero `onion|.tor` en repo. Caddy solo como rechazada `docs/personal/rejected-decisions.md:72` R14 (L7 sana con Cilium Envoy Gateway). Piezas existentes: `apps/portfolio-site/base/cloudflared-deployment.yaml:1-15`, `contracts/contract.yaml:493-508`, routes headscale, `docs/til/2026-11-01-cloudflare-tunnel-outbound-only-no-desec-edge.md:7`. Patrón vigente: tor daemon `HiddenServicePort 80 127.0.0.1:<port>` → Caddy HTTP plano `reverse_proxy` + `Onion-Location`; admin con client-auth v3. Refs: community.torproject.org/onion-services/setup/, onionservices.torproject.org/apps/base/containers/howto/, blog.froth.zone Caddy onion. `reverse_proxy` Caddy hacia `.onion` vía SOCKS: OPEN/no confirmado.

## 5. Torrent — PENDING relanzar con AirVPN

Snapshot vigente `odd/tasks/arr-stack-first-deployment.md:82-106` + `odd/tasks/qbittorrent-server.md:14,46` + FREEZE L6 2026-11-10 pre-purchase. Gluetun nativo PF = PIA/Proton/Perfect Privacy/PrivateVPN; AirVPN static manual 5 puertos (corregido 2026-11-11, antes decía ≤20); Windscribe efímero 7d; Mullvad/Nym/IVPN fail PF. Burst model: ticket 1-mes, ≤4-5 meses/año gana a anual; buy 1 mes, extender día 25 si queue >30% o ratios <0.5. AirVPN PASS todos los unskippables en snapshot (~€7 mes), pero falta re-verificación primaria 2026 (precio checkout, PF count, .conf WG, jurisdicción/auditoría, gluetun docs) → relanzar en esta sesión como slice separado.
