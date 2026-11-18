# feat/decloud-geo-cal — Clima + Calendar + Maps

Status: Active
Lane: ~/workspaces/homelab.feat-decloud-geo-cal — branch feat/decloud-geo-cal off forgejo/main (952d20f2d)

## Specs

S1 — "Necesito integrar en mi Home Lab todos los servicios básicos que proveen los mainstream cloud providers como Google, Meta, etcétera. Se me ocurre que podríamos empezar con el deployment de OpenStreetMaps and Weather. Necesito ver el clima."
S2 — "Tengo un HA Proxy Layer 4 desplegado. Lee en el host. Pero creo que fue desplegado en Kubernetes. Que es para el Torrenting y el acceso a mi Tailscale VPN."
S3 — "Voy a hacer un nómada digital y programador cobrendes con un 150k UST al año en average y espero apuntar a más. Entonces necesito tener todo mi código del Homeb orientado para esa vida nómada digital. Planeo tenerlo corriendo en una BPS."
S4 — "necesito obviamente un harness que mejore mi investigación y búsqueda de países a los que viajar, análisis, costo, etc etcétera. Deberíamos sincronizar entonces y o extender este setup de geocoder tiles, etc. de maps hosted con ese prompt."
S5 — "El tema es que también voy a pasar épocas donde esté más de dos años o quizás más estable en una casa que me compre. No viajando. Y ahí sí tengo que tener la infraestructura más óptima posible. Para esa casa fija."
S6 — "Añadí este intent a tu current analysis. Y repetí todas tus recomendaciones. También hace una distinción entre lo pago y 100% free. Así después hacemos un roy analysis."
S7 — "Sobre las Utils, crea una MD de reference y documentala. Pero lo voy a analizar en otro WorkTree" — OUT OF SCOPE aquí, vive en docs/utils-reference (f9ce567e4). No tocar Utils en este lane.
S8 — "Entonces es viable desplegar Clima Calendar y Maps en un solo WorkTree y plan OD executable. Si es así, crea el WebTree y ODD Broad que haga la implementación y la ejecución del deployment lo más óptimamente posible."
S9 — "Tener muy en cuenta la documentación y estandarización del clúster. Ya que muy probablemente esto requiera 8 years, contexto incluso en PKM o Cisadmin quizás, refinanción en Agents MD, Skills, Agentic y demás. Ya que prácticamente cada tool requiere un contexto procedural específico. OpenMTO, WTTR. N, Gradical. Etc. etc."
S10 — "Así que tenés que crear una task, o incluso ejecutar la voz ahora en paralelo. Que solo tenga como prioridad un multi-scouting research y deep analysis de todo el stack de agentic skills que debemos crear. Agentic oriented, obviamente."
S11 — "Y después la documentación human guide para poder explicarme todo el subsistema y o varios subsistemas. Que implica Clima Calendar Maps y quizás otra tool o dominio de usage que implique este deployment."

## Tasks

- T1 [x] Lane abierta + ODD base como commit #1
- T2 [ ] Multi-scout skills agénticos (delegado, solo evidencia): qué skills crear por tool (open-meteo/wttr, radicale/baikal, photon/tileserver/valhalla), molde por skill, qué va a sysadmin vs homelab vs pkm
- T3 [ ] workload-decision-review por piloto (censos vivos, verdict table por decisión, chart vehicle, PVC, CNP, secret vehicle)
- T4 [ ] Deploy fase 1 nómada: wttr.in proxy interno + Radicale internal-only + PMTiles estático país
- T5 [ ] Deploy fase 2 casa fija: Photon país + Valhalla país + Nominatim regional (solo si T4 verde)
- T6 [ ] Human guide del subsistema (docs/guides/decloud-geo-cal.md): qué es cada pieza, cómo usarla desde Linux 10 años, cómo scouteo países
- T7 [ ] ROI tres pagos con medidas T4 (VPS grande, AirVPN, VPS edge) — no antes
- T8 [ ] Gates pre-push: check-base-integrity --all + k3d lane + fresh-session review + tokens mergeá/limpia

Route: T2 scout evidencia-only (gentle-ai-explore). T3-T6 inline o worker con Allowed edit surfaces disjuntas. Sin push/PR/merge sin orden explícita. Exposición default internal-only. Secrets solo ESO+OpenBao contract, nunca SOPS en apps/.

## Log

L1 — user 2026-11-18 verbatim S8+S9+S10+S11: "Ok, estoy de acuerdo. Entonces es viable desplegar Clima Calendar y Maps en un solo WorkTree y plan OD executable. Si es así, crea el WebTree y ODD Broad que haga la implementación y la ejecución del deployment lo más óptimamente posible. Tener muy en cuenta la documentación y estandarización del clúster. Ya que muy probablemente esto requiera 8 years, contexto incluso en PKM o Cisadmin quizás, refinanción en Agents MD, Skills, Agentic y demás. Ya que prácticamente cada tool requiere un contexto procedural específico. OpenMTO, WTTR. N, Gradical. Etc. etc. Así que tenés que crear una task, o incluso ejecutar la voz ahora en paralelo. Que solo tenga como prioridad un multi-scouting research y deep analysis de todo el stack de agentic skills que debemos crear. Agentic oriented, obviamente. Y después la documentación human guide para poder explicarme todo el subsistema y o varios subsistemas. Que implica Clima Calendar Maps y quizás otra tool o dominio de usage que implique este deployment."
L2 — 2026-11-18: lane feat/decloud-geo-cal abierta off forgejo/main. Utils excluido por S7. Siguiente: T2 scout skills en paralelo, sin bloquear T3.
L3 — 2026-11-18: GPG desbloqueado por humano, commit 92fdb53ff verificado. Privado (sin upstream: `git rev-parse @{u}` = fatal no upstream) → rebase a forgejo/main 9f5d2a57f, integrity PASS 1-ahead/0-behind. Censo fase-1 PROVISIONAL (cached, sin kubeconfig): wttr app-template/sin PVC/sin scrape/internal-only vía internal-gateway + egress por gost :8888 (bloqueador: gost CNP solo media); Radicale app-template/longhorn-strict-local+RustFS lane PROVISIONAL/app-stateful/ESO bcrypt/internal-only; PMTiles app-template estático/longhorn-distributed sin backup/app-ephemeral. Decisiones: wttr con salida vía gost sin API key inicial, cache emptyDir; Radicale en namespace propio; PMTiles servidor estático con Range; priorityClass según tabla skills. Siguiente: T4 scaffolds.
L4 — 2026-11-18: T4 hecho ambos: Radicale `2e30a01` (digest sha256:cc586f75…) + Tiles `aed2659` (nginx 1.31.7-alpine sha256:b5047b9b…, PVC longhorn-distributed 5Gi) + skills×5 + guía humana `92d0b89`. Weather: NO deploy wttr.in (sin imagen oficial, fork 2016 amd64-only, sample roto, pánico sin WWO key) — veredicto en decloud-weather. Rebase a bde1d3f85 PASS 5-ahead/0-behind. k3d omitido: host con k3s+cilium vivos, staggered. Follow-ups: poblar extract país, ESO bcrypt, k3d validate-cnp, push/PR con tokens.
L5 — 2026-11-18: shape corregido a app-template 5.3.0 real (probes custom/spec, service.controller, defaultPodOptions, persistence configMap/secret — moldes atuin/headplane/forgejo-runner). Radicale: configmap /config/config (auth none slice 1), uid 2999, tcpSocket, digest pin. ESO: /tmp/radicale-secrets.yaml dry-run VERDE (anchor antes de rustfs), external-secret.yaml en repo pero FUERA de kustomization hasta ceremonia. Gates: kustomize OK x2, validate-changed L2+L3 PASS 4/4, kubeconform 22/22. 595b4257a.
L6 — 2026-11-18: CI run 1200 rojo REAL en L2+L3 render once: identity-plane coverage NEW 2 (radicale/tiles sin fila ni filtro). Fix `5f5bfb9`: ExternalAuth edge en ambas rutas + grant lines en authelia + 2 filas edge/one-factor. Local: coverage PASS 74/baselined 6/NEW 0, validate-changed 6/6, kubeconform 36/36. Push 5f5bfb9, esperando CI.
L7 — 2026-11-18: run 1202 (d86e4d4d) rojo en payload contract, no en coverage (PASS 74/NEW 0): unknown-manifest + reachability por external-secret.yaml huérfano. Fix 39d3c03: git rm del manifest (copia en /tmp/radicale-external-secret.yaml); la ceremony slice lo re-agrega cableado + entrada. Local: build OK, secrets-contract PASS.
