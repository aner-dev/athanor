# Privacy & anonymity guides — índice curado con verificación de URLs

Curaduría verificada por fetch el 2026-11-16 (viva = fetcheada OK en la
sesión; rota = probada y falló). Grados según
`~/sysadmin/docs/conventions/anonymity-threat-model.md` (E0 cualquiera la
verifica, E1 la corrés vos, E2 promesa, E3 marketing). Mapeo R1-R7 temático:
la cobertura real la dicta el `verdict.yaml` de cada servicio, no este índice.

## 1. The Hitchhiker's Guide to Online Anonymity (anonymousplanet)

- Home canónica (viva, v1.2.6): `https://anonymousplanet.net/`
- Guía completa una página: `https://anonymousplanet.net/guide/`
- Changelog: `https://anonymousplanet.net/changelog/`
- Espejos (el onion v3 está declarado caído por el propio sitio):
  `https://anonymousplanet.net/mirrors/`
- Cubre: R1 (no reusar credenciales/inbox), R2 (identificadores), R3
  (higiene de identidad), R5 (opsec de proceso). Grado E1→E2 (checklist
  verificable a mano). Homelab: metodología de perfiles por compartimento.
- Límite declarado por el propio texto: no protege vs adversario estatal.

## 2. Tor oficial

- Hub canónico (las viejas `tb-manual` y `/docs/` redirigen acá):
  `https://support.torproject.org/`
- El daemon: `https://support.torproject.org/little-t-tor/`
- La más valiosa (confirma `socks5://127.0.0.1:9050`, `TestSocks 1`,
  `SafeSocks 1`): `https://support.torproject.org/little-t-tor/troubleshooting/check-for-leaks/`
- Man page (default `SocksPort` 9050, `IsolateSOCKSAuth` on,
  `IsolateDestAddr`): `https://manpages.debian.org/unstable/tor/tor.1.en.html`
- torsocks (bloquea UDP, default 9050):
  `https://manpages.debian.org/testing/torsocks/torsocks.1.en.html`
- Descarga Tor Browser: `https://www.torproject.org/download/`
- Cubre: R1/R4 (fuga de DNS = desanonimización), aislamiento de circuitos
  por identidad. Grado E2. Homelab: base del R4 y del egress SOCKS5.
- No verificado: wiki torsocks oficial (403 en la sesión), `man.torproject.org` (no resuelve).

## 3. EFF Surveillance Self-Defense

- Home: `https://ssd.eff.org/`
- Starter (tu plan de riesgo): `https://ssd.eff.org/playlist/want-security-starter-pack`
- Veterano (verificar identidad, metadatos):
  `https://ssd.eff.org/playlist/online-security-veteran`
- Básicos: `https://ssd.eff.org/module-categories/basics`
- Cubre: R1/R7 (modelo de riesgo), R2/R3/R6 (identidad, metadatos). Grado E1.
  Homelab: por dónde empezar cada compartimento antes de tocar herramienta.

## 4. Qubes OS + Whonix (aislamiento estructural)

- Qubes vigente (`www.qubes-os.org/doc` es cáscara JS, no rinde):
  `https://doc.qubes-os.org/en/latest/user/how-to-guides/how-to-organize-your-qubes.html`
  (qubes = compartimentos, vault offline, Split GPG; Whonix como ProxyVM).
- Whonix: `https://www.whonix.org/wiki/Documentation`,
  `https://www.whonix.org/wiki/Anonymity` (gateway/workstation, Tor forzado).
- Cubre: R1/R3/R7 (Qubes), R1/R2/R4 (Whonix). Grado E2. Homelab: patrón
  vault/split-keys y gateway Tor dedicado como north star del egress.

## 5. Privacy Guides (selector de herramientas)

- Home: `https://www.privacyguides.org/en/`
- Threat modeling: `https://www.privacyguides.org/en/basics/threat-modeling/`
- Browsers (incluye Tor Browser):
  `https://www.privacyguides.org/en/desktop-browsers/`
- Cubre: R7 (modelar amenaza), selección E1. Es índice, no procedimiento.
- Ojo: `.../en/tor-browser/` da **404 probado** — no citarla.

## Cómo usar este índice (orden del threat ranking)

1. Separación de network path por compartimento (Tor/VPN, nunca entry común).
2. Sin cross-links de pago/teléfono/recovery.
3. Perfiles de browser separados.
4. Estilometría y metadata (horas, keys, commits).
5. E2EE donde vive el contenido.
6. Cero datos personales reales.
7. Postura de logs del proveedor (E2, último).

Veredictos a `privacy/<service>/verdict.yaml` en sysadmin; identity map al
store excluido (ADR-014), jamás al repo ni a Engram.
