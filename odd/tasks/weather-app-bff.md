# ODD Foundation: weather-app-bff (feat/weather-app-bff) — mini app-BFF via gost

Status: Active
Lane: ~/workspaces/homelab.feat-weather-app-bff — branch feat/weather-app-bff off forgejo/main (072fe2f72)
Parent track: odd/tasks/weather-proxy.md (PR #1137 merged as ad0d97b06, scaffold inerte + ADR-161).
Authorized by: user 2026-11-29 ("dale, ejecuta lo que sigue de punta a punta entonces").

## Specs

S1 — "S-connect-gap: (a) mini app-BFF vía gost" (decisión operador 2026-11-29, descarta (b) form-2: ni open-meteo ni met.no publican rangos estables).
S2 — Reemplazar los 4 stubs 501 por proxy_pass reales con caché, UA propio y rate-limit headers; probar 200 cacheado.
S3 — "Angostar el ingress del CNP (sacar workaround world/host, dejar solo cilium-envoy)" + diferencial media.
S4 — Validar k3d-local-dev + gates + PR. Breezy contra prod queda post-merge (el teléfono no alcanza k3d).

Constraints: ADR-122 form 1 (egress solo a gost:8888, sin toFQDNs); src/ lane ADR-074 (código en src/weather-bff, Containerfile + digest pin + USER numérico + .containerignore, podman build --format oci); app-template 5.3.0; Nano tier; probes httpGet /healthz reales; sin secretos (HTTPS_PROXY gag env, no credenciales); sin /metrics (ausencia declarada).

## Tasks

- T1 [ ] Lane + feature doc as commit #1
- T2 [ ] src/weather-bff (stdlib-only, tests) + Containerfile + build + push registry.athanor.local + digest
- T3 [ ] HelmRelease → imagen app (env proxy, httpGet /healthz, emptyDir /cache; retirar nginx-config) + CNP angosto
- T4 [ ] Gates locales + k3d disposable-full (gost + weather, validate-cnp, 200 cacheado, teardown) + diferencial media
- T5 [ ] Push + PR + review; merge solo con token

Route: inline. k3d teardown agent-owned (skill §6, cluster de esta sesión).

## Log

L1 — user 2026-11-29 verbatim: "dale, ejecuta lo que sigue de punta a punta entonces" (sobre: mini app-BFF, reemplazar stubs, angostar CNP, diferencial media, k3d + gates + PR).
L2 — 2026-11-29: lane feat/weather-app-bff abierta off forgejo/main (072fe2f72). Registry alcanzable (DNS 192.168.100.241, /v2/ → 401). k3d lane: disposable-full (hay cambio CNP).
L3 — 2026-11-29: src/weather-bff stdlib-only (tests 8/8, smoke local MISS→HIT con atribución). Imagen buildeada podman --format oci, pusheada por operador como :8988e816, digest sha256:1721ddec… pinneado y verificado (crane manifest OK). podman-login task falló (falta property forgejo_registry_token en OpenBao gt) pero había credenciales vigentes — follow-up credencial fuera de este lane. Gates: kustomize 297 PASS, secrets-contract PASS, check-adr --base PASS, base-integrity PASS.
L4 — 2026-11-29: k3d intento 1 falló pre-cluster (k3d lee DOCKER_HOST, no DOCKER_SOCK; el script solo exportaba el segundo). Socket podman vivo, sin restos (k3d list vacío, sin .k3d-*). Fix aplicado, reintento lanzado.
L5 — 2026-11-29: k3d BLOQUEADO ambiental (2 intentos) el nodo server muere al arrancar — k3s standalone corre con --privileged pero el contenedor k3d no tiene delegación de cgroups en podman rootless de este host. Skill k3d-local-dev: registrar comando+evidencia y usar prueba de contenedores descartables con cobertura reducida declarada. Fallback ejecutado con la imagen REAL: red podman wtest + gost real (:8888) + weather-bff real → /healthz 200, /forecast 200 MISS→(con /cache escribible)HIT, /yr 200, allowlist 400, log de gost con 7 refs a upstreams (cadena proxy probada). Bug real encontrado y fixeado: makedirs(/cache) mataba el arranque sin emptyDir → ahora best-effort (commit fix). Teardown completo (contenedores+volumen+red fuera; sin prune). Cobertura reducida declarada: CNPs validadas por schemas+gates (kubeconform 5/5 incl. ambas CNP, validate-kustomize 297 PASS, coverage NEW 0); veredicto Cilium live queda para post-merge vía net-probe. PENDIENTE: push operador de :f183281c → digest → pin → gates → PR.
L6 — 2026-11-29: digest operador sha256:941c2cf3… pinneado (commit), manifest verificado, gates locales PASS (kubeconform 5/5 bundle, kustomize 297 PASS, coverage NEW 0, check-adr --base PASS, base-integrity PASS). PR en curso.
L7 — 2026-11-29: PR #1145 abierto + label type:feature. Incidente: etiqueté por error el #1138 (PR ajeno chore(deps) de Renovate) con type:feature; revertido de inmediato y verificado vacío (estado original: solo sumaba el mío). Tracker y digest fijos en el push.
