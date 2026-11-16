---
name: arr-movies-series
description: >
  Trigger: radarr, sonarr, prowlarr, jellyfin, naming, quality profiles,
  TRaSH, feat/radarr. L2+L3a del arr-stack: indexers SSOT, hardlinks,
  naming Jellyfin-flavoured. Sin MATERIAL secreto.
license: Apache-2.0
---

# Movies & Series

Scope: homelab repo only. Prowlarr (L2) + Radarr/Sonarr (L3a) + Jellyfin (L4). Shapes TRaSH-grade, no click-ops.

## Invariants
- Mismo FS obligatorio (hardlinks + atomic moves default); Remote Path Mapping = síntoma de mount roots divergentes.
- Prowlarr SSOT de trackers; **no syncea download clients**; `Full Sync` choca con config-as-code.
- Naming Jellyfin: folder `[imdbid]/[tvdbid]`, ID en file mejor que en folder, filtrar reservados, `Season {season:00}`.
- Quality: Quality > CF > protocolo > indexer; Proper "Do Not Prefer"; perfil HD Bluray+WEB 6–15GB/1080p (Remux 20–40GB pega en 810GB).
- **Configuración como código, no Recyclarr (decidido 2026-11-15)**: Recyclarr descarga sus templates por HTTPS, así que con el defecto de egress FQDN vigente es un pod que nunca puede poblar nada. El vehículo es **JSON vendorizado + script**: `apps/media/radarr/profiles/cf/*.json` (byte-idénticos a TRaSH, con `sha256` y `trash_id` en `PROVENANCE.md`) y `mise run radarr:profiles`, idempotente y con `--dry-run` que no abre un socket. Reconsiderar Recyclarr cuando el egress sane.

## Metadata egress (the proxy plane, 2026-11-16)

`toFQDNs` es una **caché**, no una regla: cuando el proxy FQDN de Cilium está
mudo (`received=0`, caché vacía) las APIs de metadata mueren con
`EHOSTUNREACH 113` aunque el DNS resuelva, y la política se lee como si cubriera
al peer. La respuesta del stack es un forward proxy en el mismo namespace
(`apps/media/gost`: HTTP CONNECT `:8888` + SOCKS5 `:1080`), `HTTP_PROXY` /
`HTTPS_PROXY` / `NO_PROXY` en el cliente y una lane `toEndpoints` al proxy en el
CNP del cliente. Nunca lo "arregles" abriéndole `toEntities: world` al cliente, y
nunca borres la regla `toFQDNs`: se queda para el día que el datapath se repare.
La prueba es un par: un lookup autenticado desde el pod del cliente devuelve 200
**y** el log del proxy muestra `[http] <podIP> -> http://:8888 -> <host>:443`.
El razonamiento completo, incluido el caveat de k3d (probar contra el pod IP,
nunca contra el ClusterIP): `docs/til/2026-11-16-cilium-fqdn-proxy-mute-forward-proxy.md`.

## Procedimiento
1. Prowlarr primero (indexers + Sync Level), después Radarr (movies-first), Jellyfin monta `media/` RO por `http` en LAN.
2. Jellyfin admin + *arr UIs Tailnet-only; solo consumers con `*.athanor.local`.

## Configuración como código — la mecánica que costó medirla

Fuente de verdad operativa: `docs/guides/radarr-library-procedure.md`. Acá, solo lo que no es obvio y se paga caro:

- **El perfil no es un artefacto de TRaSH.** TRaSH publica la escalera de calidades como **captura de pantalla** y los scores en tablas; los Custom Formats sí son JSON exportable. Por eso el perfil es *nuestro* (`hd-bluray-web.spec.json`, derivado y atribuido) y los CFs son de ellos, vendorizados sin editar.
- **Trampa 1 — la forma del JSON no es la del API.** TRaSH exporta `specifications[].fields` como **objeto** (`{"value": 95}`); el API v3 los quiere como **array** de `{name, value}`. Enviarlos tal cual devuelve `HTTP 400 $.specifications[0].fields`. El importador de la UI hace esa traducción en silencio, y por eso los archivos *parecen* listos para POSTear. El script los proyecta.
- **Trampa 2 — Radarr no descubre root folders.** Que el init container cree `/data/media/movies` no alcanza: hasta que el manager no lo sabe, no hay dónde importar y Manual Import no ofrece nada. El script lo reconcilia desde `rootFolder` en el spec.
- **Trampa 3 — la env de la API key se aplica al arrancar.** `RADARR__AUTH__APIKEY` es la variable documentada (namespace `AUTH`), pero tras cambiar una referencia a un Secret **`pod Running` no es evidencia**: el pod tiene que haber nacido *después* de que la env fuera efectiva, o el probe mide la encarnación anterior. Síntoma: 401 con la key correcta; un restart lo pasa a 200.
- **Datos de configuración bajo `apps/` van en JSON.** `scripts/validate-yaml.sh` valida esquema de Kubernetes sobre **todo** `*.yaml` ahí; un archivo de datos produce hallazgos espurios de `yayamlls`.
- **Verificación por efecto, en este orden**: `GET /api/v3/system/status` (¿está?), `POST` de los CFs, `GET /api/v3/qualityprofile` (score sum y negativos), `GET /api/v3/rootfolder` (¿existe y es accesible?), y una **segunda corrida** que debe dar `0 created / 0 updated / N unchanged`.
