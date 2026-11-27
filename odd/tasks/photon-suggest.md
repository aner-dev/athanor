# feat/photon-suggest — autosuggest por prefijo con Photon

Status: Active
Lane: ~/workspaces/homelab.feat-photon-suggest — branch feat/photon-suggest off forgejo/main

## Specs

S1 — "Pon ciudad e y ya me está saliendo recomendado ciudad evita y demás… Limitar eso a tres o cinco". Autosuggest por **prefijo**, acotado.
S2 — Medido: Nominatim **no hace prefix search**. `q=Ciudad Evita` → 2 resultados; `q=Ciudad Ev` → **0**; `q=Lanú` → **0**. Ninguna configuración lo cambia: matchea palabras completas. La UI de autosuggest ya existe (#677) pero no tiene motor que la sostenga.
S3 — Photon 1.3.0 (komoot, Apache-2.0), un solo `photon-1.3.0.jar`, **modo embedded** (sin OpenSearch externo), importa por defecto **desde la base PostgreSQL de Nominatim**. Sirve en `:2322`.
S4 — Medido: la base de Nominatim tiene `listen_addresses='*'`, así que Photon puede ser un pod aparte sobre `nominatim.geocode.svc:5432`, sin sidecar ni compartir ciclo de vida.
S5 — "La ceremonia de secretos la autorizo… creá el user y la password, siguiendo los estándares del clúster". Credencial de servicio generada por converge (`generator: random:hex32`, `rotationClass: generated`, `rotationOwner: converge`), no `human-ceremony`: no hay login humano, la consume otro pod.
S6 — Rol **nuevo** `photon`, no reutilizar `www-data`: rotar `www-data` acoplaría la credencial de Photon a la de Nominatim y un desajuste deja gunicorn sin base. `photon` solo lee (`GRANT SELECT`).
S7 — Aislamiento: CNP en `geocode` que admite 5432 solo desde el namespace `suggest`; CNP en `suggest` con egress a geocode:5432 y world:443 solo para bajar el jar.
S8 — El jar se descarga en un initContainer y **se verifica por sha256** antes de usarse; nada se sirve sin verificar.

## Tasks

- T1 [ ] Import `full` de Nominatim completado y verificado (barrio + POI por nombre)
- T2 [ ] Proposal del contrato + `contract:apply --dry-run` + apply
- T3 [ ] `bao:converge` genera el material; rol `photon` creado en la base con esa password (por stdin, sin material en argv ni logs)
- T4 [x] Manifiestos Photon: namespace, ExternalSecret, HelmRelease, CNP, HTTPRoute `suggest.athanor.local`, ReferenceGrant, kustomization, adopción
- T5 [x] Fila en identity-plane-coverage
- T6 [x] Autosuggest del viewer apunta a `suggest.athanor.local`
- T7 [ ] Verificación por efecto: `suggest?q=Ciudad+Ev` devuelve Ciudad Evita; 3-5 filas; latencia aceptable

## Log

L1 — 2026-11-19: el operador autoriza la ceremonia de secretos y pide ejecutar de punta a punta.
L2 — 2026-11-19: T4/T5/T6 completadas en la lane: `apps/suggest/**` (namespace PSS baseline, ExternalSecret sobre `k8s/suggest/photon`, HelmRelease app-template 5.3.0 con `persistence` top-level y el jar verificado por sha256 en un initContainer, CNP con la lane de Cilium#49297, HTTPRoute + ReferenceGrant), la fila `suggest.athanor.local` en el contrato de identidad y el autosuggest del viewer contra `GET /api?q=&limit=5` con adaptador GeoJSON. La lane de 5432 se abrió en el CNP de geocode. T7 queda pendiente: la verificación por efecto necesita el import terminado y el pod sirviendo. Gate corrido: `kustomize build apps/suggest/base`, `kustomize build apps/`, `scripts/validate-changed.sh forgejo/main`, `helm template` (persistence renderiza el PVC y el mount `/data`), `node --check` del JS del ConfigMap, `tests/scripts/test-identity-plane-coverage.sh`.
L3 — Decisiones de implementación que el handoff no fijaba: (1) el import también lleva `-data-dir /data`, porque el default de Photon es `./photon_data` en el cwd y el serve buscaría un índice que el import nunca escribió; (2) `$PGPASSFILE` se escribe con la línea en formato libpq `host:port:database:user:password`, no solo la password, para que el archivo sea un pgpass real; (3) el `?v=` de `app.js` no existía en la base de esta lane (vive en `fix/tiles-service-probe`, sin mergear), así que este slice lo introduce con token semántico.

## Handoff técnico (pines y decisiones ya tomadas — no re-investigar)

Hechos medidos o resueltos en esta sesión:

- **Contrato ya aplicado:** `suggest/photon-secrets`, propiedad `db_password`, `random:hex32`, creada en OpenBao (`secret/k8s/suggest/photon`). El ExternalSecret debe consumir `db_password`.
- **Rol de base ya creado:** `photon` (LOGIN, SELECT sobre `public`, sin escritura). Índice `idx_placex_country_code` creado por `postgres`, así que Photon no necesita permisos de DDL.
- **Conectividad:** la base escucha en `0.0.0.0:5432`; el Service es `nominatim.geocode.svc.cluster.local:5432`. Hoy está **bloqueado por CNP** (`No route to host` medido): hay que abrir 5432 en `apps/geocode/base/networking/cnp.yaml` solo desde el namespace `suggest`.
- **Jar:** `https://github.com/komoot/photon/releases/download/1.3.0/photon-1.3.0.jar`, 98 MB, `sha256:a89707c0045e4807b2a1180e132e68e108d998709f48b6c94b98a6e281f571a5`. Se descarga **una vez** en un initContainer y se verifica el sha256 antes de usarlo.
- **JRE:** `eclipse-temurin:21-jre` digest `sha256:ca73b4d3961703d6d7830a4361f49ef0478f8f28b39defc07bb72f4cc7f834f6`.
- **Modo embedded:** Photon 1.3.0 no necesita OpenSearch externo. Datos en `/data/photon_data` → PVC 5Gi **`local-path`** (Longhorn no puede agendar, ver `odd/tasks/geocode-local-path.md`).
- **CORS:** Photon lo hace nativo con `-cors-origin https://tiles.athanor.local`; el HTTPRoute **no** necesita los headers CORS.
- **Tope de resultados:** `-max-results 5` aplicado en el servidor, además del límite del cliente.
- **Password:** nunca por argv. El contenedor escribe `$PGPASSFILE` (0600) desde la env del Secret y Photon lee de ahí.
- **API para el viewer:** `GET /api?q=<texto>&limit=5` → GeoJSON `FeatureCollection` con `properties.name` y `geometry.coordinates` `[lon, lat]`. El viewer hoy espera la forma de Nominatim (`display_name`, `lon`, `lat`): necesita un adaptador.

Archivos a tocar (Allowed edit surfaces del worker):

```
apps/suggest/base/namespace.yaml
apps/suggest/base/security/external-secret.yaml
apps/suggest/base/helm-release.yaml
apps/suggest/base/networking/cnp.yaml
apps/suggest/base/networking/route-http.yaml
apps/suggest/base/networking/reference-grant.yaml
apps/suggest/base/kustomization.yaml
apps/suggest/production/kustomization.yaml
apps/kustomization.yaml
apps/geocode/base/networking/cnp.yaml
apps/tiles/base/networking/viewer-config.yaml
docs/conventions/identity-plane-coverage.md
odd/tasks/photon-suggest.md
```

Molde: copiar la forma de `apps/geocode/base/**` (namespace PSS, HelmRelease app-template 5.3.0 con `persistence` **top-level**, CNP con la lane `fromEntities: [ingress, world, host]` de Cilium#49297, HTTPRoute con ReferenceGrant) y de `apps/radicale/base/security/external-secret.yaml` para el ExternalSecret.
