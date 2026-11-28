# God's Eye View vs tiles.athanor.local — auditoría de anonimato

Status: Done · Date: 2026-11-28 · Purpose: responder "¿God's Eye View es anónimo y seguro?" con evidencia del deploy local.
Method: estándar del host `~/sysadmin/docs/conventions/anonymity-threat-model.md` (grados E0-E3, requisitos R1-R7) + `skills/anonymity-audit/SKILL.md`. Solo lectura, sin secretos.

## Veredicto

God's Eye View es buen aporte OSS como visor inspectable, y es **no-anónimo por arquitectura**.
No reemplaza a `tiles.athanor.local`: son categorías opuestas. Tiles es mapa base soberano sin egress;
GEV es dashboard que vive de hablar con decenas de endpoints públicos. Cada vista deja metadata
(IP + timestamp + bbox/zoom + fingerprint). Gratis no significa anónimo; keyless igual expone IP.

Si te repreguntan, respondé así:

- **¿Es anónimo?** No. Ni en modo keyless. Cada tile/foto/pano/query sale con tu IP y huella.
- **¿Es seguro?** Higiene razonable para demo local (secretos en server, sin open-relay, CSP, loopback por default),
  pero no es servicio hardeneado de producción. Su propio SECURITY lo dice.
- **¿Requiere pago?** No para arrancar (Esri + OSM + vuelos/satélites/cámaras keyless). Sí para 3D fotorealista
  Google (billing medido), Cesium ion más allá del tier personal no-comercial, y voz OpenAI.
- **¿Lo integro al HomeLab / descarto tiles?** No. Mantené tiles. GEV, si acaso, como juguete fuera del cluster.

## Qué es cada lado

### Tiles (este repo, fase 1)

- `apps/tiles/base/README.md:1-10` — "PMTiles estático país (fase 1)", `tiles.athanor.local` → internal-gateway
  websecure → ClusterIP 8080, `nginx-unprivileged:1.31.7-alpine` pineado, Range nativo, PVC 5Gi
  `longhorn-distributed` re-generable sin backup, "Sin `/metrics` → NO scrape. Sin egress."
- Serving sin proceso extra: `apps/tiles/base/networking/route-http.yaml:12,38-40` (host + backendRef `tiles:8080`,
  solo `/` PathPrefix, auth edge vía Authelia ext-authz).
- Docroot separado del build: `apps/tiles/base/helm-release.yaml:100-106` (`subPath: tiles`, claim root con
  pbf/tmp no publicado) + `apps/tiles/base/networking/nginx-config.yaml:25-29` (`deny all` a
  `^/(data|tmp|lost+found|build)/`).
- Viewer 100% local: `apps/tiles/base/networking/viewer-config.yaml:9-13` ("Every asset is local… a CDN would hand
  a third party a request per visit — the exact leak this subsystem exists to avoid"), vendor
  `/vendor/maplibre-gl.js`, `/vendor/pmtiles.js`, glyphs en `location.origin` (`:21,123,124,147`),
  `ARCHIVE = "/argentina.pmtiles"` (`:142`). Pines en el builder: `apps/tiles/base/extract/cronjob-argentina.yaml:71-99`
  (maplibre-gl 4.7.1 + pmtiles 3.2.1 con sha256, fetch una vez). Egress solo del builder:
  `apps/tiles/base/extract/cnp.yaml:5-19` (world:443, sin `toFQDNs` por ADR-122). Serving:
  `apps/tiles/base/networking/cnp.yaml:8-25` (ingress solo desde cilium-envoy, `egress: []`).
- `docs/guides/decloud-geo-cal.md:9` — "mapa país estático (PMTiles servido por nginx con Range).
  Sin daemon, sin telemetría, sin queries afuera." WHAT en `.agents/skills/decloud-tiles/SKILL.md:11-20`.
-Downstream interno pineado al viewer: geocode `apps/geocode/base/networking/route-http.yaml:18-38`
  (ACAO `set` a `https://tiles.athanor.local`), routing `apps/routing/base/networking/route-http.yaml:12-31`
  (incluye `POST, OPTIONS`), suggest sin headers en route (`apps/suggest/base/networking/route-http.yaml:15-23`)
  porque Photon lo pinea nativo (`apps/suggest/base/helm-release.yaml:137` `-cors-origin https://tiles.athanor.local`).
  Cobertura en `docs/conventions/identity-plane-coverage.md:120-124`.
- Asimetría conocida a auditar después: tiles responde `*` (`nginx-config.yaml:33,65,74,89`) mientras el
  downstream pinea origen único; el wildcard no tiene comentario que lo justifique.

### God's Eye View (upstream `bilawalsidhu/gods-eye-view`)

- Producto: "spy-satellite simulator… Except the data is real" — globo 3D que fusiona señales públicas live.
  Corre en Node 24 `localhost:4173` (o Docker/Pinokio), browser WebGL pesado, voz + MCP.
- Keyless arranca: Esri World Imagery + terrain keyless, fallback OSM; vuelos, satélites, terremotos, cámaras,
  radio, lanzamientos sin keys (README Quick Start). Pagás solo el upgrade: Cesium ion (gratis personal
  no-comercial elegible), Google Maps key con billing (Map Tiles + Street View + Places/Geocoding), OpenAI para voz.
- Código MIT, datos NO: `DATA_SOURCES.md` — Google propietary, TeleGeography CC BY-NC-SA, Mapillary/KartaView/
  Panoramax CC BY-SA, OpenSky no-comercial research, etc. Atribución obligatoria en app.
- Seguridad declarada (`SECURITY.md`): cliente local-first de datos **públicos**, no producción hardeneada.
  Secrets con billing quedan en server (`server/providers/`), browser solo recibe 3 keys client-side
  (Google Maps, Cesium ion, Mapillary). CSP real, sin arbitrary-URL fetch, caps y errores sanitizados,
  Provider Settings solo loopback, LAN opt-in explícito con advertencia de que cualquiera en esa red gasta tu cuota.

## Auditoría R1-R7 (resumen)

| Req | Veredicto | Por qué |
|-----|-----------|---------|
| R1 credencial única | fail con keys | Google billing + Cesium/OpenAI/AISStream/Mapillary resuelven a tu identidad/pago. Keyless zafa de cuenta pero no de IP. |
| R2 no tracking | E2 claimed, no pass | Decenas de third-parties por diseño; el test E1 (requests a terceros) da positivo siempre. |
| R3 cero datos reales | fail con keys | Billing GCP + soporte/recupero piden datos reales. |
| R4 funciona sobre Tor | fail/unknown | Sin soporte declarado; Maps/Cesium/HLS/rate-limits por IP se degradan o bloquean. Sin E1 corrido. |
| R5 no sharing identificable | fail | El producto ES compartir tu interés (bbox+tiempo) con terceros: Esri, Google, Mapillary, OpenSky, AISStream, NOAA, NASA, GDELT… |
| R6 no retención | E2 claimed máx | Promesas de ventana corta, pero con IP+fingerprint+billing son logs identificables. |
| R7 no recupero futuro | fail | Sin E0 (sin E2EE con clave que el proveedor nunca vea, sin borrado irreversible probado). |

Network-path gate: `egress` fail (browser directo a Esri/Mapillary/KartaView/CDN/Panoramax/Québec 511/YouTube/Cesium/Google + server a NOAA/OpenSky/AISStream/CelesTrak/NASA/GDELT); `fingerprint` fail (un perfil WebGL reuseado linkea); `kill_switch/dns/webrtc` unknown (sin E1); `tor_vpn_ordering` fail como compartimento (VPN/Tailnet/IP residencial comparten salida; Tor no soportado). `pending_e1`: egress real con proxy-log, leak WebRTC/DNS, Tor funcional completo.

## Metadata que deja (aunque sea keyless)

IP + timestamp + bbox/zoom + layer + user-agent/fingerprint en: cada tile Esri, foto Mapillary/KartaView/Panoramax,
pano Street View (factura), stream de radio (el broadcaster ve tu IP directo — lo dice el propio SECURITY),
clip Québec 511 y player YouTube (solo cargan tras Play justamente por eso), queries ADS-B/AIS/satélites/meteo.
En modo server, sale con la IP pública del host — peor: un compartimento contamina al resto si comparten salida.
VPN solo traslada la confianza al proveedor (falso sustituto según tu estándar), no anonimiza.

## Valor OSS (lo justo)

A favor de la comunidad: MIT inspectable, sin open-relay (solo feeds registrados, redirects validados, bodies
capados, errores sanitizados, logs con keys redactadas), localhost por default, `allowedHosts`, gate cross-site en
endpoints de costo, DATA_SOURCES honesto con carve-outs y qué remover si sos comercial. Bueno para aprender/demo
y para robar ideas puntuales (ej. FIRMS/GIBS como fuente opt-in estilo open-meteo). En contra para tu objetivo:
anti-air-gap por diseño, licencias no-libres mezcladas, billing y telemetría de terceros, y nada de lo que ya
tenés (PMTiles país offline, Valhalla país, Nominatim/Photon propios) te lo da.

## Decisión asociada a tiles

Mantener `apps/tiles/` y su contrato (CORS pineado al viewer, egress cero en serving, vendor local).
GEV no entra al cluster; si querés probarlo, lane separada fuera del cluster (laptop/Pinokio/Docker localhost),
perfil de browser dedicado, sin keys con tu identidad, radio/YouTube/Québec apagados, asumiendo que esa IP queda
marcada. Re-auditar si algún día se propone egress nuevo o si cambia el wildcard ACAO de tiles.

Evidencia base: scout `apps/tiles/**`, `docs/guides/decloud-geo-cal.md`, `.agents/skills/decloud-{tiles,routing,geocode}`,
`docs/conventions/identity-plane-coverage.md:120-124`, upstream `README/SECURITY.md/DATA_SOURCES.md` (fetch 2026-11-28).
