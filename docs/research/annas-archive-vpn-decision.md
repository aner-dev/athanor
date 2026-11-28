# Anna's Archive + VPN: decisión de research, sin implementación

**Veredicto (2026-11-22): docs-only.** La feature sigue en modo research/ADR; no se compra VPN, no se dona a Anna's Archive, no se crean credenciales ni se despliega adquisición. ADR-132 permanece `Proposed`. La decisión humana pendiente es el proveedor/pago y la postura legal; la infraestructura no puede decidirla.

## Quick path

1. AA no vende por título: donación member-key para API de descarga, no search API.
2. La compra de VPN desbloquea **qBittorrent**, no AA.
3. El camino recomendado es índice local + torrent list público (`/dyn/torrents.json`), con torrenteo compartmentado.
4. Ningún gate de pago, legalidad o expose está cerrado; por eso este slice solo documenta.

## Estado de la feature

| Ítem | Estado | Evidencia |
|---|---|---|
| `upstream:odd/tasks/acquisition-vpn-planes.md` | Draft, branch `feat/acquisition-vpn-planes`, `single-pr`, `disposable-full` | `F:upstream:odd/tasks/acquisition-vpn-planes.md:9-12` |
| T1 repo map, T2 research externo, T3 ADR de riesgo, T5 compartment verdict | cerradas | `F:...:24-30` |
| T4 arquitectura, T6 metadata/query offline, T7 torrent binding/seed/kill-switch | **abiertas** | `F:...:27-30` |
| ADR-132 scope de AA | `Proposed`, esperando operador | `F:docs/adr/132-annas-archive-scope.md:3` |
| VPN | sin comprar; qBittorrent en `replicas: 0` | `P:docs/guides/arr-stack-standards.md:3`, `F:...:39` |

`F` = `/home/aner/workspaces/homelab.feat-acquisition-vpn-planes`; `P` = este worktree. Nota de consistencia: L7 del task afirma que T4 cerró, pero T4 sigue sin check (`F:...:27,52`); se registra, no se corrige acá.

## Qué es realmente Anna's Archive

- **No hay producto comprable por título.** La donación única desde USD 2.80, cripto, abre una member-key con cuota en ventana de 18 h; el tier enterprise son "decenas de miles de USD" con SFTP (`F:docs/adr/132...:54-57`).
- La API estable es `GET /dyn/api/fast_download.json?md5=…&key=…`; requiere key. No hay search API (`F:...:50-53`). Los "paid API" de terceros son revendedores, no AA.
- `/dyn/torrents.json` es público y sin auth; el seeding es voluntario, sin ratio ni duración, y solo pide aviso al seedear ≥50 TB (`F:...:37-41,50-53`).
- Escala: 1.1 PB / 322M archivos / 93.9% mirrored; `aa_derived_mirror_metadata` es **28.9 TB / 15,567 archivos / 28 torrents** (`F:...:45-49`). "Índice liviano" es una afirmación falsa.
- El path HTTP por defecto es lento, con waitlist y Cloudflare Turnstile; Tor Browser en Safer/Safest falla el challenge (`F:...:58-60`). Los torrents son para mirroring, no para pedir un libro puntual.
- Riesgo legal: tres sentencias por default —Apress USD 19.5M, Atlantic USD 322M e injunción permanente, OCLC pide borrar datos derivados de WorldCat incluyendo torrents—; son defaults, no hechos probados en contradictorio (`F:...:19-28`). En *Kadrey*, discovery pidió identificar a quienes aprobaron descargas y decidieron sobre seeding; un registro interno de Meta dice que el seeding sería "legally not okay" (`F:...:30-35`). La enforcement alcanza registradores e intermediarios (WeLib nombra PIR, Cloudflare y Tucows, `F:odd/tasks/...:50`).

## Proveedores: medido vs pendiente

| Proveedor | Hecho registrado | Veredicto parcial |
|---|---|---|
| Mullvad | donación privada de co-owner a partido político, desautorización pública, sin cambio técnico/crypto/breach; PF removido en 2023 | FAIL por PF y alignamiento ético; **no** decir "comprometido" (`P:docs/research/vpn-mullvad-ivpn-privacy-roi.md:9-20`) |
| IVPN | $6/mo, Cure53 anual desde 2019, cash/Monero, multi-hop; **sin PF** desde 2023 | PASS daily/phone, FAIL torrent (`:24`) |
| NYM | $8/mo, ~100KB/s, 2TB/mo, sin `.conf`/OpenVPN; P2P permitido desde 2026-10-28 | No sirve para gluetun/router; checkout y device limit abiertos (`:26`) |
| Proton/Tuta | la frase "we kill based on metadata" es de Michael Hayden, no de Proton; Tuta guarda 7 días sin IPs | compartimentar, no consolidar (`:28`) |
| AirVPN | 5 puertos estáticos, Client Area sin API, WG `:1637/UDP`, Italia, sin audit independiente hallado | PASS funcional para arr-plane a ~€7/mo, pero requiere re-verificación 2026 (`F:...:37-43`) |

Regla del repo: verificar precio fresco antes de comprar, empezar por un mes, nunca pagar un año upfront (`P:docs/guides/torrent-provider-criteria.md:122-125`). Los agentes presentan candidatos; quien tilda la fila es el operador (`:6-10,166-174`).

## Decisiones que siguen siendo humanas

1. **Proveedor y pago**: elegir A/B/C, monto y mes; AA donation/member-key e identidad asociada.
2. **Postura legal**: ADR-132 solo recomienda A; la opción C exige una posición legal escrita por alguien competente (`F:docs/adr/132...:66-70,116-118`).
3. **Exposición**: private = Tailnet-only, nunca ruta pública temporal; toda superficie pública nueva necesita threat sketch (`P:docs/conventions/website-exposure.md:16-17,34-35`).
4. **DNS/TLS**: ADR-122 prohíbe `toFQDNs` y prioriza proxy; TLS público LE Full Strict sin `noTLSVerify`; DNS/NS/tunnel y secretos son manuales (`website-exposure.md:42-43,78-80`).
5. **Coherencia de IP**: Prowlarr busca desde IP de casa y qBittorrent descarga por VPN; el operador debe aceptar o examinar ese mismatch (`criteria:60-65`).

## Por qué este slice no puede implementar

- No hay postura de riesgo aceptada: ADR-132 está Proposed.
- La opción recomendada A prohíbe automatización y datos en reposo de AA (`F:docs/adr/132...:66-70`).
- Member keys/cuentas no pueden entrar a OpenBao mientras ADR-132 esté Proposed (`:126-127`).
- T4/T6/T7 siguen abiertas, no hay componente AA, y Prowlarr requiere UI humana.
- El plano de torrenteo está físicamente abajo (`replicas: 0`) antes de la compra.

## Afirmaciones a no repetir

- "Comprar VPN desbloquea AA": falso; desbloquea qBittorrent.
- "Los metadatos son un índice liviano": falso; 28.9 TB.
- "Mullvad fue technicalmente comprometido": no medido; es fallo ético/PF.
- "La frase de metadata es de Proton": es de Michael Hayden.
- "Nym desaconseja P2P": stale; P2P permitido.
- "AirVPN ofrece hasta 20 puertos": corregido a 5 estáticos.
- "Tor es el plano de torrenteo": falso (ADR/arr-stack standards).
- "Hay indexers de libros y `toFQDNs` funciona": falso.

## Siguiente paso

Convertir este research en decisión firmada: elegir postura A/B/C, proveedor y presupuesto. Hasta entonces, no hay slice de implementación autorizado.

## Fuentes

- Locales: `upstream:odd/tasks/acquisition-vpn-planes.md`, `upstream:docs/adr/132-annas-archive-scope.md`, `docs/research/vpn-mullvad-ivpn-privacy-roi.md`, `docs/guides/torrent-provider-criteria.md`, `docs/conventions/website-exposure.md`, `docs/guides/arr-stack-standards.md`.
- Worktree `feat/acquisition-vpn-planes` para los archivos `F`.
