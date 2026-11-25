# Workload conformance plan — Ente Photos (museum + web)

- **Feature:** `odd/tasks/ente-photos-deployment.md`
- **Engine / pinned version:** Ente Museum `ghcr.io/ente/server@sha256:f8c33e9bc1d5b7079dcda51522dd9f4fb28d93bef8655d95be54a978acc43408` (tag `c2e571c599222ef6f8349dcc638bf23e0d885e21`); Ente Web `ghcr.io/ente/web@sha256:01d8dfb3495d69d7d32ed962866307e4ae05a8d4ea55b4411afdc0d342f12c16` (tag `ce7e41f9f91a5de65f80663331f0ab00737f18cd`) (`apps/ente/base/helm-release.yaml:50-57,70-77`); HelmRelease vehicle bjw-s app-template `5.3.0` (`infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:8,13,17`)
- **Lane:** `L2-L3 local` — manifests, schema, ADR governance, base integrity, CNP structure, secret shape gates only; no live API, database, S3, gateway, or phone results claimed
- **Intake:** deployment-intent block absent — evidence chain is `odd/tasks/ente-photos-deployment.md` L1-L5, L11-L15, and the upstream/local facts in §1
- **Phase:** `post-exec full` — 2026-11-25 (written after local gates executed; no pre-exec skeleton is backfilled)

> Provenance: every assertion below was executed from this worktree on 2026-11-25. No live cluster, Ente API, database, S3, gateway hop, or Android client result is claimed. `FILLED` is a shape verdict only.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `apps/ente/base/helm-release.yaml` | L2 | 2026-11-25 | Museum + web controllers, exact image pins, ENTE_* env contract, probes on `/ping` (museum) and `/` (web), secretKeyRef shape, ADR-052 pod labels, scratch emptyDir, no museum.yaml mount |
| F2 | `apps/ente/base/networking/route-api.yaml` | L2 | 2026-11-25 | HTTPRoute `ente-api.athanor.local` → `ente-museum:8080` at root; single DNS label per house convention; internal-gateway parentRef |
| F3 | `apps/ente/base/networking/route-http.yaml` | L2 | 2026-11-25 | HTTPRoute `photos.athanor.local` → `ente-web:3000`; Tailnet-only exposure |
| F4 | `apps/ente/base/networking/cnp.yaml` | L2 | 2026-11-25 | Museum CNP: ingress from `ingress` entity on :8080; egress to CNPG on :5432 (namespace + `athanor.io/db-engine`), to `s3.athanor.local` on :443 (toFQDNs), to `ingress` entity on :443; Web CNP: ingress only on :3000 |
| F5 | `apps/ente/base/storage/cluster-postgresql.yaml` | L2 | 2026-11-25 | CNPG `ente-db` 1 instance, 5Gi + 3Gi WAL on `longhorn-strict-local`, Barman 30d → `s3://athanor-backups/ente/`, `inheritedMetadata.labels` for ADR-052 + `db-engine`, bootstrap secret `ente-db`, `sslmode: require` via env |
| F6 | `apps/ente/base/security/external-secret-db.yaml` | L2 | 2026-11-25 | ESO `ente-db` projects `db_username`/`db_password` from `k8s/ente/ente` |
| F7 | `apps/ente/base/security/external-secret-s3.yaml` | L2 | 2026-11-25 | ESO `ente-s3` projects `s3_access_key`/`s3_secret_key` from `k8s/ente/ente/s3` |
| F8 | `apps/ente/base/security/external-secret-secrets.yaml` | L2 | 2026-11-25 | ESO `ente-secrets` projects `key_encryption`/`key_hash`/`jwt_secret` from `k8s/ente/ente` |
| F9 | `apps/ente/base/security/external-secret-backup.yaml` | L2 | 2026-11-25 | ESO `ente-backup` projects Barman creds from `k8s/ente/ente/backup` |
| F10 | `docs/adr/147-ente-photos-deployment-vehicle.md` | L2 | 2026-11-25 | Vehicle decision: bjw-s app-template; community chart rejected (non-vendor, `latest` tags, inline secrets, label/CNP/observability/secret conflicts) |
| F11 | `docs/guides/ente-mobile-integration.md` | L2 | 2026-11-25 | Android 7-tap developer settings; endpoint `https://ente-api.athanor.local` verified from phone; S3 endpoint `https://s3.athanor.local` in presigned URLs; `ENTE_S3_B2_EU_CEN_REGION=us-east-1` required (SigV4 `MissingRegion`); CORS in bucket `cors.json`; internal CA as user cert on phone; split-DNS via Blocky |
| F12 | Upstream `ente-io/ente` source: `server/cmd/museum/main.go` (health `/ping`), `s3config.go` (SigV4 region), `mobile/apps/photos/android/.../network_security_config.xml` (user CA opt-in) | L1 | 2026-11-25 | Museum registers `/ping` (DB ping), no `/health`; `/metrics` on separate :2112; Viper env replacer maps `ENTE_*`; AWS SDK v1 fails without region; Android app trusts user CAs |
| F13 | `docs/conventions/workload-conformance-standard.md` + `tests/conformance/workload-plan-TEMPLATE.md` + `scripts/check-workload-plan.sh` | L2 | 2026-11-25 | Plan shape, class vocabulary, envelope decoupling rules, fail-closed §6 block requirements |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| health / readiness endpoint (`/ping` on :8080) | present | F1, F12 |
| authenticated status/version endpoint | absent | F1, F12 — Museum exposes no documented authenticated status endpoint; `/metrics` is on separate :2112 listener |
| self-hosted API schema or docs surface | absent | F12 — no OpenAPI/Swagger route documented in upstream source |
| structured logs + settable level | absent | F1, F12 — upstream source (`server/cmd/museum/main.go`, `server/Server.js`) documents `/ping` and `/metrics` but no structured log format or runtime level change endpoint |
| data model reachable over the API | absent | F1, F12 — no documented API for library/item enumeration |
| observable scan/reload trigger | absent | F1, F12 — no documented config-reload or scan trigger |
| upstream test suite asserting the same thing | absent | F12 — upstream tests not consulted; plan relies on local gates only |
| renderable HelmRelease + Kustomize | present | F1, F2, F3, F4, F5 |
| schema-valid rendered resources | present | F13 |
| ADR governance (chart vehicle, storage, secrets, CNP, labels) | present | F10, F5, F6-F9, F4, F1 |
| base integrity against `forgejo/main` | present | F13 |
| CNP structure (Gate B whitelist, Gate A exact match, Gate C namespace pin) | present | F4 |
| ESO secret shape (4 ExternalSecrets, correct paths/properties) | present | F6, F7, F8, F9 |
| bucket `cors.json` shape | absent | F11 — live bucket gate, human-owned |
| Android client enrollment + endpoint verification | absent | F11 — human ceremony, phone required |
| Android photo upload + recovery round-trip | absent | F11 — human ceremony, phone required |
| DB PITR + object-generation restore drill | absent | F5, F11 — human ceremony, named owner/date required |

### Unverified surfaces

- Nothing here proves that Museum accepts the configuration, that the database connects, that S3 signatures succeed, that the gateway admits traffic, that the phone resolves/reaches the endpoint, that a photo uploads/decrypts, or that a restore drill succeeds.
- The local gates prove manifest render, schema, ADR governance, base integrity, CNP structure, and ESO secret shape only.

## 3. Decoupling check

- **Fix locus of every assertion below:** rendered manifests, static source inspection, schema validation, ADR compliance, base-integrity check, CNP structure — never the live cluster envelope.
- **Envelope probes this plan is not repeating:** P1 `vmservicescrape` (no `/metrics` scrape target authored — Museum's :2112 is a separate listener, not probed), P2 `vmprobe`, P3 `data-sources`, P4 `cnp-connectivity` (P4 proves policy admits; W8 proves the *structure* of the CNP matches Gates A/B/C), P5 `storage` (P5 proves PVC binds; W3 proves the *rendered* CNPG spec declares the right class/sizes), P6 `backup` (P6 proves backup lane exists; W4 proves Barman stanza is rendered), P7 `secrets` (P7 proves payload projects; W5 proves the *shape* of the 4 ExternalSecrets is correct).
- **Confirmed:** no assertion appears in P1–P7, and P1–P7 contain nothing this plan claims to prove.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Do the base and production Kustomizations render without error? | `mise exec -- bash scripts/validate-kustomize.sh apps/ente/base apps/ente/production` | `PASS: 5 \| FAIL: 0 \| SKIP (empty): 0` (exit 0) | log-assert | L2-L3 local | F1, F2, F3, F4, F5 | that Flux reconciles them live |
| W2 | Are all rendered resources schema-valid? | `mise exec -- bash scripts/validate-kubeconform.sh apps/ente` | `Valid 37 / Invalid 0 / Errors 0` (exit 0) | log-assert | L2-L3 local | F1, F13 | CRD acceptance by a live API server |
| W3 | Does the CNPG Cluster declare the correct storage class, sizes, Barman destination, and ADR-052 labels? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="Cluster") \| {storageClass: .spec.storage.storageClass, storageSize: .spec.storage.size, walSize: .spec.walStorage.size, barmanDest: .spec.backup.barmanObjectStore.destinationPath, labels: .spec.inheritedMetadata.labels}'` | `storageClass: "longhorn-strict-local"`, `storageSize: "5Gi"`, `walSize: "3Gi"`, `barmanDest: "s3://athanor-backups/ente/"`, labels include `athanor.io/requires-s3: "true"` and `athanor.io/db-engine: "postgresql"` | log-assert | L2-L3 local | F5 | that the PVC binds, Barman runs, or labels are consumed |
| W4 | Does the HelmRelease declare Barman as the sole Postgres backup plane with 30d retention? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="Cluster") \| .spec.backup \| {retention: .retentionPolicy, barmanEndpoint: .barmanObjectStore.endpointURL, credsRef: .barmanObjectStore.s3Credentials}'` | `retention: "30d"`, `barmanEndpoint: "http://rustfs.rustfs.svc.cluster.local:9000"`, credsRef points to `ente-backup` secret | log-assert | L2-L3 local | F5 | that Barman actually completes backups |
| W5 | Do all four ExternalSecrets have the correct target names, store ref, and remote key/property mappings? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="ExternalSecret") \| {name: .metadata.name, target: .spec.target.name, store: .spec.secretStoreRef.name, keys: [.spec.data[].secretKey], remotes: [.spec.data[].remoteRef.key + "/" + .spec.data[].remoteRef.property]}'` | 4 ExternalSecrets: `ente-db` (target `ente-db`, store `openbao-store`, keys `username`/`password`, remote `k8s/ente/ente`/`db_username` + `db_password`), `ente-s3` (target `ente-s3`, store `openbao-store`, keys `s3_access_key`/`s3_secret_key`, remote `k8s/ente/ente/s3`/`s3_access_key` + `s3_secret_key`), `ente-secrets` (target `ente-secrets`, store `openbao-store`, keys `ENTE_KEY_ENCRYPTION`/`ENTE_KEY_HASH`/`ENTE_JWT_SECRET`, remote `k8s/ente/ente`/`key_encryption` + `key_hash` + `jwt_secret`), `ente-backup` (target `ente-backup`, store `openbao-store`, keys `S3_ACCESS_KEY`/`S3_SECRET_KEY`, remote `k8s/ente/ente/backup`/`s3_access_key` + `s3_secret_key`) | log-assert | L2-L3 local | F6, F7, F8, F9 | that OpenBao holds the material or ESO projects it live |
| W6 | Does the Museum CNP structure match Gates A/B/C (exact matchLabels, namespace-prefixed, Gate B whitelist)? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="CiliumNetworkPolicy" and .metadata.name=="ente-museum-cnp") \| {endpointSelector: .spec.endpointSelector.matchLabels, ingressFromEntities: .spec.ingress[].fromEntities, egressToEndpointsLabels: .spec.egress[]?.toEndpoints[]?.matchLabels, egressToFQDNs: .spec.egress[]?.toFQDNs[]?.matchName, egressToEntities: .spec.egress[]?.toEntities[]}'` | `endpointSelector` has `k8s:io.kubernetes.pod.namespace: "ente"` and `app.kubernetes.io/name: "ente-museum"`; ingress `fromEntities: [ingress]` on port 8080; egress toEndpoints with `k8s:io.kubernetes.pod.namespace: "ente"` + `athanor.io/db-engine: "postgresql"` on port 5432; egress toFQDNs `matchName: "s3.athanor.local"` on port 443; egress toEntities `ingress` on port 443 | log-assert | L2-L3 local | F4 | that the policy is enforced live or admits traffic |
| W7 | Does the Web CNP structure match Gates A/B/C (ingress only, no DB/S3 egress)? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="CiliumNetworkPolicy" and .metadata.name=="ente-web-cnp") \| {endpointSelector: .spec.endpointSelector.matchLabels, ingressFromEntities: .spec.ingress[].fromEntities, egress: .spec.egress}'` | `endpointSelector` has `k8s:io.kubernetes.pod.namespace: "ente"` and `app.kubernetes.io/name: "ente-web"`; ingress `fromEntities: [ingress]` on port 3000; `egress` absent or empty | log-assert | L2-L3 local | F4 | that the policy is enforced live or admits traffic |
| W8 | Does the API HTTPRoute target `ente-museum:8080` at host `ente-api.athanor.local` with path prefix `/`? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="HTTPRoute" and .metadata.name=="ente-api") \| {host: .spec.hostnames[0], backend: .spec.rules[0].backendRefs[0].name, port: .spec.rules[0].backendRefs[0].port, path: .spec.rules[0].matches[0].path.value}'` | `host: "ente-api.athanor.local"`, `backend: "ente-museum"`, `port: 8080`, `path: "/"` | log-assert | L2-L3 local | F2 | that the Gateway resolves the route or admits traffic |
| W9 | Does the HTTP HTTPRoute target `ente-web:3000` at host `photos.athanor.local` with path prefix `/`? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="HTTPRoute" and .metadata.name=="ente-http") \| {host: .spec.hostnames[0], backend: .spec.rules[0].backendRefs[0].name, port: .spec.rules[0].backendRefs[0].port, path: .spec.rules[0].matches[0].path.value}'` | `host: "photos.athanor.local"`, `backend: "ente-web"`, `port: 3000`, `path: "/"` | log-assert | L2-L3 local | F3 | that the Gateway resolves the route or admits traffic |
| W10 | Does the HelmRelease env carry `ENTE_S3_B2_EU_CEN_REGION=us-east-1` and `ENTE_S3_USE_PATH_STYLE_URLS=true`? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="HelmRelease") \| .spec.values.controllers.museum.containers.museum.env[] \| select(.name=="ENTE_S3_B2_EU_CEN_REGION" or .name=="ENTE_S3_USE_PATH_STYLE_URLS") \| "\(.name)=\(.value // .valueFrom.secretKeyRef.key)"'` | `ENTE_S3_B2_EU_CEN_REGION=us-east-1` and `ENTE_S3_USE_PATH_STYLE_URLS=true` present | log-assert | L2-L3 local | F1, F11, F12 | that the SDK uses them correctly live |
| W11 | Does the HelmRelease probe Museum on `/ping` port 8080 (not `/health`) for both liveness and readiness? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="HelmRelease") \| .spec.values.controllers.museum.containers.museum.probes \| {liveness: .liveness.spec.httpGet.path, readiness: .readiness.spec.httpGet.path, port: .liveness.spec.httpGet.port}'` | `liveness: "/ping"`, `readiness: "/ping"`, `port: 8080` | log-assert | L2-L3 local | F1, F12 | that the probe succeeds against a live DB |
| W12 | Does the HelmRelease set `ENTE_DB_SSLMODE=require` and `ENTE_S3_ARE_LOCAL_BUCKETS=false`? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="HelmRelease") \| .spec.values.controllers.museum.containers.museum.env[] \| select(.name=="ENTE_DB_SSLMODE" or .name=="ENTE_S3_ARE_LOCAL_BUCKETS") \| "\(.name)=\(.value)"'` | `ENTE_DB_SSLMODE=require`, `ENTE_S3_ARE_LOCAL_BUCKETS=false` | log-assert | L2-L3 local | F1, F11 | that CNPG TLS + libpq `require` encrypts correctly live |
| W13 | Does the web controller carry `ENTE_API_ORIGIN=https://ente-api.athanor.local`? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="HelmRelease") \| .spec.values.controllers.web.containers.web.env[] \| select(.name=="ENTE_API_ORIGIN") \| "\(.name)=\(.value)"'` | `ENTE_API_ORIGIN=https://ente-api.athanor.local` | log-assert | L2-L3 local | F1, F11, F12 | that the SPA rewrites the placeholder correctly live |
| W14 | Does the Namespace carry `athanor.io/s3-client: "true"` (ADR-052 layer 1)? | `kustomize build apps/ente/base \| yq -r 'select(.kind=="Namespace") \| .metadata.labels["athanor.io/s3-client"]'` | `"true"` | log-assert | L2-L3 local | F1, F5 | that the operator propagates it to pods |
| W15 | Does `check-adr.sh` pass against `forgejo/main`? | `scripts/check-adr.sh --base forgejo/main` | `PASS 7/7` (exit 0) | log-assert | L2-L3 local | F10, F13 | that no future ADR collides |
| W16 | Does `check-base-integrity.sh` pass against `forgejo/main`? | `scripts/check-base-integrity.sh --base forgejo/main --all` | `PASS: base integrity holds against forgejo/main` (exit 0) | log-assert | L2-L3 local | F13 | that the base won't move before PR |
| W17 | Does `check-doc-links.sh` report no NEW findings from this branch? | `scripts/check-doc-links.sh` | zero NEW findings attributable to this branch; the single remaining NEW entry is inherited from `forgejo/main` (`.agents/skills/headscale-operator/SKILL.md`) and is not this branch's | log-assert | L2-L3 local | F13 | that no pre-existing broken links are introduced by this branch |

**Run state:** W1–W17 executed on 2026-11-25. W1 `PASS: 5 | FAIL: 0 | SKIP (empty): 0`; W2 `Valid 37 / Invalid 0 / Errors 0`; W3–W14 structure matches exactly; W15 `PASS 7/7`; W16 `PASS: base integrity holds against forgejo/main (a7dfab1c8)`; W17 `NEW 1`, that one inherited from the base and reproducible on `forgejo/main` without this branch.

## 5. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 17 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | live Museum API, live DB connect, live S3 signing, gateway hop admission, phone DNS/TLS/enrollment, Android upload/recovery, DB PITR + object-generation restore drill |
| Blocked assertions | Bucket `cors.json` → human (RustFS `cors.json` gate); 4 OpenBao payloads (`cluster:contract-apply` + `bao:converge`) → human; Android enrollment + CA install → human; Android upload/recovery proof → human; Restore drill (named owner + date) → human |
| Envelope verdict (not this plan's) | `scripts/check-testing-contract.sh` → `INCOMPLETE` expected offline |
| Pre-PR phase | `unverifiable` + `INCOMPLETE` = **INCOMPLETE, not a pass** |

The manifest render, schema, ADR governance, base integrity, CNP structure, and ESO secret shape are proven. That is not a deployment approval: the workload is authored, not yet visible in a running cluster, and every live surface is blocked on human ceremonies.