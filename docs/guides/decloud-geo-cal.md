# Decloud Geo-Cal — guía humana

Subsistema clima+calendar+maps internal-only para vida dual nómada/VPS y casa fija.

## Qué es cada pieza

- **Calendar** `radicale.athanor.local`: CalDAV/CardDAV. Tus eventos/contactos en files planos versionables, sync DAVx5/Thunderbird/iOS. Sin auth en slice 1 (probar sync), ESO bcrypt después.
- **Tiles** `tiles.athanor.local`: mapa país estático (PMTiles servido por nginx con Range). Sin daemon, sin telemetría, sin queries afuera.
- **Weather**: NO hay servidor propio en este lane (ver por qué abajo). Clima desde `curl`/Breezy contra open-meteo público vía Tailnet, sin cuenta.
- **Fase 2 (casa fija)**: Photon país + Valhalla país + Nominatim regional. Solo cuando T4 mida disco/RAM reales.

## Por qué no hay wttr.in self-hosteado

Sin imagen oficial (fork 2016 amd64-only), Dockerfile sin CONFIG, sample que no carga
(`token` vs `key` + `UnmarshalStrict`), y pánico sin WWO key. Forzar el fork es
peor que no tenerlo: binario de 10 años sin parches. Slice futuro: build-from-source
con config propia y `baseUrl` keyless explícito — o proxy mínimo a open-meteo.

## Uso Linux 10 años

- Calendar: `vdirsyncer`/`khal` contra `https://radicale.athanor.local`, backup restore = copiar /data.
- Tiles: `https://tiles.athanor.local/{z}/{x}/{y}.pbf` en QGIS/FacilMap local.
- Países: extracts en `/data/*.pmtiles`, un archivo por país, rebuild con planetiler cuando viajas.
- Costo/visa/internet: tabla a mano (Numbeo scrapeado NO — ToS + ética), WB-PPP + CSV INFORM + GHO + Ookla bucket.

## Agéntico

Skills: `decloud-weather/calendar/tiles/geocode/routing` en `.agents/skills/`.
WHAT en cada skill, HOW en `workload-decision-review` + molds linkding/gost/beets/ddns-updater.
Muertos heredados: `namespace-contract`, `internal-app-exposure`, `values-review` no existen —
inlinear labels/exposure o crear el owner.
