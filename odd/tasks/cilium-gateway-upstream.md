# fix/cilium-gateway-upstream — Cilium ingress-reply root cause + fix/upgrade

Status: Active
Lane: disposable-full (k3d-local-dev S6: CNP/network/Flux-structure; app/instant lanes do NOT apply)

## Objective

Pinpoint why Gateway Envoy upstream TCP to pod backends never completes (SYN arrives, pod SYN-ACKs, Envoy never ACKs → `upstream connect ... reset reason: connection timeout`, `cx_connect_fail` grows, `rq_success` stays 0), while same-source-IP host/pod L4 flows complete. Decide: Cilium config fix vs version upgrade; file upstream issue with evidence.

## Problem

- Post-reboot 2026-11-02: all L7 `ProxyRedirect` flows stuck (SYN_RECV pile-up, BPF CT `Tx 0`), Gateway 503 global.
- After reboot + Forgejo CNP L7→L4 (live): kubelet/ClusterIP/SSH healthy, Gateway→Grafana (L4) recovered, but Gateway→Forgejo still 503 with identical symptoms at TCP level.
- Kernel proof: conntrack `mark=524288` (`0x80000` = identity `ingress << 16`) on all stuck flows; completed flows `mark=0`. Endpoint 471 BPF policy correct (ingress 3000 L4/NONE, verdict `allow`), endpoint `ready`, no failed controllers.
- iptables/mangle/TPROXY base verified sane by human (`CILIUM_PRE_mangle` matching, NOTRACK rules present).
- Remaining hypotheses: (H1) stale BPF-CT hijack of Envoy 4-tuples; (H2) reply-path drop for ingress-marked sockets (TPROXY/cgroup mark interaction); (H3) Cilium 1.20.3 + k3s 1.34 + TCX + external Envoy version bug.

## Why

Gateway is the only HTTPS/API ingress; with it partially down, Forgejo API/PR creation is blocked and every worktree's delivery loop is degraded. The Forgejo L4 CNP (branch `fix/forgejo-cnp-l4`, 7 commits pushed) removes the L7 SPOF but does NOT fix Gateway→pod TCP.

## Scope

- In: k3d repro (Cilium 1.20.3, Gateway API, L7 allow-all CNP vs L4 CNP), BPF CT/policy dumps of exact failing flows, `cilium.l7policy` upstream-filter behavior on gateway clusters, upgrade-or-config decision matrix, upstream issue draft.
- Out: merging anything to `forgejo/main` from here; touching the live node beyond read-only `kubectl`/`cilium-dbg` (no BPF flushes, no restarts — done enough); secrets (name only, never print).

## Constraints

- Pre-merge validation runs ONLY in disposable k3d loop (skill k3d-local-dev); never against prod.
- k3d fidelity limits (per skill): no main-only Gateway listeners, no prod DNS/tunnel/S3/Longhorn/single-node limits — a clean repro still proves the datapath bug; a non-repro does NOT disprove it (record either way).
- Known k3d informational failures stay informational (cilium-cli#399, cilium/cilium#41979).
- Live cluster is post-merge single-writer; this worktree never `kubectl apply`s to prod.

## Tasks

- [ ] T1 (repro): k3d disposable-full `fix-cilium-gateway-upstream` (k3s v1.34.5-k3s1, Cilium 1.20.3 per skill pins), Flux bootstrap of slice branch, deploy minimal backend (http-echo) + Gateway HTTPRoute + two CNPs (L7 allow-all vs L4). Reproduce: gateway→backend via L7-policy CNP. Record repro yes/no with Envoy `cx_connect_fail`/`rq_success`.
- [ ] T2 (pinpoint): during repro gateway curl, capture `cilium-dbg bpf ct list` for backend IP + `bpftool map dump id <CT>` (human runs doas batch) + `cilium-dbg monitor --related-to <ep>`; classify H1/H2/H3. Human batch: `doas sh -c 'bpftool map dump id 44' | grep -B3 -A10 '<backend-ip>' | head -100` within 60s of the curl.
- [ ] T3 (decision): config fix (TPROXY off / L4-only doctrine / Envoy version pin) vs Cilium upgrade — matrix with blast radius, rollback, validation gates.
- [ ] T4 (upstream): draft issue for `cilium/cilium` with bundle (versions, `cilium status`, CNP pair, monitor excerpt, CT excerpt, marks). Human files it (or authorizes `gh issue create` — foreign repo, no local remote impact).
- [ ] T5 (repo fix if config-side): minimal PR against `forgejo/main` with L2+L3 scoped validation + base-integrity; chained behind `fix/forgejo-cnp-l4` if still unmerged.

## Acceptance

- H-classification recorded with command outputs (no inferred evidence).
- Either a validated repo-side fix with green L2+L3, or an upgrade proposal with rollback plan, or a filed upstream issue number — or an honest negative (no repro in k3d + documented limits).
- Live node untouched by writes from this worktree.

## Log

L1: 2026-11-02 live incident (Forgejo 0/1 + Gateway 503 global) → reboot fixed host-L7 and gateway->Grafana; gateway->Forgejo still 503 with Envoy-specific SYN-ACK loss; evidence in `docs/til/2026-11-02-cilium-l7-proxy-outage.md` (branch fix/forgejo-cnp-l4) + Engram topic `cilium-l7-outage-2026-11-02`.
L2: Worktree created from `forgejo/main@058c38e7`; lane disposable-full per k3d-local-dev S6/S4 (CNP/network). Human authorized session; privileged host commands stay human-executed.

## Log (cont.)

L3: 2026-11-02 ~14:1xZ — Flux revirtió el live-L4 (CNP vuelve a L7, pod bc9zl 0/1, endpoints vacíos). Gateway 503 TOTAL otra vez (Forgejo Y Grafana) con el Envoy nuevo (gj7k8): sospecha de xDS `cilium.NetworkPolicy` incompleto en el Envoy nuevo (logs: `initial fetch timed out` para ese tipo) con filtro upstream `cilium.l7policy` en fail-closed para TODOS los backends. El dump `bpftool map dump id 44` vacío fue mapa equivocado: id 44 es `cilium_ct_any4_global` (no-TCP); los flujos TCP viven en `cilium_ct4_global` — buscar su id con `bpftool map show | grep -E 'ct4'` (suele ser `cilium_ct4_global`). La prueba de marks por kernel (`0x80000` = ingress trabado, `mark=0` completa) SIGUE válida y es la evidencia central.
L4: push/SSH por `.243:2222` andan cuando el pod tiene endpoints (ventanas live-L4); la API/HTTPS (gateway) es lo caído. Rama `fix/forgejo-cnp-l4` (7 commits) pusheada, PR bloqueado por API.
L5: 2026-11-02 ~14:35-15:30Z — T1 REPRO SÍ (H1/H2, causa en proxy; no H3-blanket). Cluster efímero `fix-cilium-gateway-upstream` (k3d 5.9.0, k3s v1.34.5-k3s1, Cilium 1.20.3, Gateway API experimental v1.7.0, LB pool 10.90.0.0/24, Gateway Accepted+Programmed VIP 10.90.0.0; fixtures en `repro/`: echo-l7 10.0.0.81 + CNP L7 allow-all, echo-l4 + CNP L4, Gateway+2 HTTPRoutes, curl-client). Diferencial observado: `curl ClusterIP echo-l7` → `503 upstream connect error ... connection timeout` (8s); `curl ClusterIP echo-l4` → `200 l4-ok` (0.5ms). `cilium-dbg envoy admin clusters` DURANTE el curl fallando: `ingress-cluster::10.0.0.81:80::cx_connect_fail::1`, `rq_error::1`, `rq_success::0` (fuera del fallo: el cluster no existe). `bpf ct list global | grep 10.0.0.81` durante el fallo: entradas `ProxyRedirect` con `RxFlagsSeen=0x1b TxFlagsSeen=0x00` (backend mudo) + handshakes `Rx 0x06/Tx 0x12` con RST. Gateway VIP (10.90.0.0, Host l7.test/l4.test): ambos timeout 15s http=000 — pierna sin programar (admin del agent lista solo 3 listeners, sin listener :80 del gateway; no es evidencia H3). Gates: `validate-cnp` VERDE (`All CCNPs and CNPs valid!` ambas CNPs); `connectivity test` full 2 corridas: 29/80 failed = 2 conocidos de plataforma (pod-to-hostport exit 7, pod-to-service) + egreso-externo a 1.1.1.1/k8s.io (sin salida en sandbox) + 9 tests con fallos L7 in-cluster reales misma firma (echo-ingress-l7×2, client-egress-l7/pod-to-pod y variantes method/set-header/port-range) + check-log-errors solo por drift-warnings del agent tras el upgrade (sin restart, inducido por el harness). Conclusión: L7-proxiado roto en TODO el datapath 1.20.3, L4 sano (echo-ingress plano y client-egress pasan). Harness: socket rootful humano `/run/podman-rootful/podman.sock`; operator requirió CRDs experimentales (tlsroutes/backendtlspolicies/referencegrants v1) y LB-IP pool; `cilium-config debug` revertido a false tras diagnóstico. Siguiente recomendado (T2): pinpoint H1 vs H2 con `monitor --related-to` + bpftool ct4 del flujo exacto en ventana 60s (humano ejecuta doas), luego T3 matriz config (doctrina L4-only, ya validada como workaround) vs upgrade con rollback; bundle para upstream listo con estos outputs.
L6: 2026-11-02 ~17:05-17:20Z — T2 cierre en loop desechable (2do cluster, pod echo-l7 10.0.0.226 = endpoint 3216): `monitor --related-to 3216` durante curl fallando muestra SOLO 2× `-> proxy port 14992 ... SYN` (identidad 33628->58931), silencio total después (sin forward al pod, sin drop verdict; único drop en ventana: ICMPv6 RouterSolicitation irrelevante). `bpf ct list` durante el fallo: IN `ProxyRedirect Rx 0x02/Tx 0x00` + OUT `RevNAT=7 Rx 0x00/Tx 0x02` (el proxy emite SYN upstream y jamás vuelve SYN-ACK). Endpoint 3216: policy Enabled, proxy-port 14992 derivado de CNP `backend-l7-allowall`. H1-vs-H2 NO separable en este vantage (sin drop verdict no hay deny de policy/fib; el silencio apunta a stall del socket upstream — bpftool del mapa `cilium_ct4_global` en nodo vivo queda como batch humano fuera del loop). T3 MATRIZ: (A) config L4-only — workaround VALIDADO (k3d 200 + live Grafana recupera con L4; vive en rama fix/forgejo-cnp-l4), blast radius = se pierde granularidad HTTP en policy, rollback = re-aplicar CNPs L7, gates = diferencial k3d + L2/L3; (B) upgrade Cilium 1.20.3→siguiente — candidato porque el quiebre es L7-wide (no Gateway-específico), requiere research de changelog/issues antes de tocar prod, rollback = helm rollback al chart 1.20.3 + revalidar diferencial, gates = k3d repro L7 en verde + suite L7 in-cluster en verde. RECOMENDACIÓN: (A) ahora para desbloquear gateway/API (desbloquea el PR), T4 filear issue con bundle k3d gateway-independent (CNP L7 + suite stock, sin depender de Gateway API v1.7.0), (B) follow-up solo con issue confirmado. T4-routing: SÍ filear (autorizado). T5: sin cambio repo desde ESTA rama (diagnóstico; el fix vive en la otra rama) — se registra y no se fuerza scope.
L7: 2026-11-02 ~17:25Z — T4 CERRADO: issue fileado como cilium/cilium#49784 (`gh issue create --repo cilium/cilium`, cuenta aner-dev, URL verificada https://github.com/cilium/cilium/issues/49784; body gateway-independent con bundle k3d + suite stock; draft borrado del worktree). T5 CERRADO sin cambios (no-op según routing T3). Aceptación T1–T5: H-clasificación H1/H2 registrada con outputs (L5+L6), issue upstream fileado (#49784), sin fix repo desde esta rama por decisión (no por omisión), nodo vivo intacto (cero writes desde este worktree). Teardown pendiente al cierre de esta entrada.
L8: 2026-11-02 ~18:xZ — Bisección 1.20.2 NEGATIVA (experimento a pedido): cluster k3d recreado con receta idéntica salvo `cilium install --version 1.20.2` (desvío registrado; sin gateway — la pierna diferencial no lo necesita). Resultado idéntico: L7 directo → `503 upstream connect ... timeout` (8.1s), L4 directo → `200` (0.87ms); subset suite `echo-ingress-l7,echo-ingress` → 2/5 failed (los dos L7, los 3 restantes pasan). Conclusión: NO es regresión del patch 1.20.3; el defecto es previo a 1.20.3 o compartido con el entorno (k3s 1.34.5, kernel 7.1.9, kubeProxyReplacement, defaults L7). Follow-up publicado en #49784 (issuecomment-6583755313) con este dato, cumpliendo lo prometido en el body. Recomendación revisada: (A) L4-only sigue en pie como desbloqueo (válido en 1.20.2 y 1.20.3); (B) upgrade de patch pierde sustento como fix — queda como higiene, no como cura; la causa raíz (versión anterior vs kernel/TCX/k3s) sigue en el thread upstream y/o batch bpftool en nodo vivo (opcional, humano). Sin cambios repo desde esta rama; teardown del cluster 1.20.2 al cierre.
