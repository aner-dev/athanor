# ODD Foundation: weather-proxy (feat/weather-proxy) — nginx BFF for public weather

Status: Active
Lane: ~/workspaces/homelab.feat-weather-proxy — branch feat/weather-proxy off forgejo/main (2d90d1ced)
Authorized by: user 2026-11-29 (plan deeply + execute end-to-end + ADR punta a punta).

## Specs

S1 — "quiero tener una FOSS infrastructure para el calendario el clima y demás típicas features de home labers" + "sería ideal usar lo mismo en el celular es decir usar aplicaciones en el celular FOSS sobre clima y demas"
S2 — "no hay alternativas a open-meteo? porque es el mejor? quiza hay otro, o no?"
S3 — "8G de ram para open-meteo no es opcion, demasiado pesado, tengo 80% RAM usage ahora mismo! quiza, para 'weather' tengo que descartar self-hosting y usar servers publicos? y en ese caso, la opcion 1 es la mejor? o MET norway podria ser mejor? porque? pirate weather es pesado? quiero cosa ligeras, cuanto pesan y demandan CPU+RAM tienen todos?"
S4 — "tengo HAProxy y gost desplegados, no deberiamos quiza usar esos mismos engines y setupear otro proxy mas para open-meteo? analiza deeply"
S5 — "mi prioridad es elegir la mejor opcion a largo plazo y con mejor valor funcional, cual es?" → nginx-unprivileged dedicado (ver ADR-161).
S6 — "crea la ADR del proxy elegido, ya que fue un rationale ADR de punta a punta"

Constraints: ADR-122 Accepted (toFQDNs inadmisible hasta canary verde; orden: forward proxy → toCIDRSet → toFQDNs). Egress del BFF vía gost :8888 con toEndpoints (no toFQDNs). Internal-only vía internal-gateway/websecure. Sin PVC (cache reconstructible en emptyDir). Sin ESO/SOPS (sin secretos). Sin scrape (nginx sin /metrics; declarar ausencia).

## Tasks

- T1 [x] Lane + feature doc as commit #1 (0073be40)
- T2 [x] ADR-161 nginx BFF + INDEX atomic + check-adr.sh PASS (2nd commit)
- T3 [x] apps/weather/proxy/base manifests (namespace, helm-release, nginx-config, cnp, route-http, reference-grant, README) + production passthrough, inert (no activation line yet) + gost CNP form-1 lane + identity-plane-coverage row (3rd commit)
- T4 [x] Render gates: kustomize build OK (9 docs), kubeconform 6/6 con schemas del repo, validate-kustomize 297 PASS, validate-kubeconform 2579/0, check-adr PASS, base-integrity PASS, secrets-contract PASS. Live/k3d + Breezy 200 → follow-up (S-connect-gap decidido: mini app-BFF).
- T5 [x] PR #1137 creado + label type:feature. Fresh-review: diff leído en sesión fresca (reviewer), scope == task, grep secretos limpio, 4/4 commits G + Signed-off-by. Merge aprobado por operador.

Route: inline (parent). No scouts beyond completed evidence. No push/PR/merge without explicit token per step.

## Log

L1 — user 2026-11-29 verbatim: "ok, planea todo deeply, y si estas listo para ejeuctar, eejcutalo de punta a punta. Y crea la ADR del proxy elegido, ya que fue un rationale ADR de putna a putna"
L2 — 2026-11-29: lane feat/weather-proxy creada off forgejo/main (2d90d1ced). Explorers cerrados: weather providers, Radicale vs Baikal, Android pairing, haproxy/gost reuse, gateway engines. Decisión: nginx BFF dedicado, egress vía gost (ADR-122). ADR-160 ocupada (soulseek) → nueva es ADR-161.
L3 — 2026-11-29: 3 commits (0073be40 tracker; ADR-161+INDEX; manifests+coverage+gost-lane). Gates locales PASS. S-connect-gap abierto: nginx no origina HTTPS vía CONNECT de gost; /forecast,//air-quality,/geocoding,/yr en 501 hasta decidir (a) mini app-BFF con HTTPS_PROXY o (b) enmienda form-2. Sin 200 live reclamado.
L4 — 2026-11-29 decisiones del operador: (a) mini app-BFF vía gost (descarta form-2: ni open-meteo ni met.no publican rangos estables; snapshot rotaría); merge #1137 ahora como scaffold inerte (sin línea de activación, nada reconcilia). Follow-up: app-BFF con HTTPS_PROXY + caché propia, reemplaza stubs, prueba k3d + Breezy 200.
