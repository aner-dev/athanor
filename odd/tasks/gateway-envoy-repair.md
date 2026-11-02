# fix/gateway-envoy-repair — Repair the gateway-Envoy→pod upstream leg

Status: Active
Lane: live post-merge single-writer for PROD READS ONLY; any prod write (BPF flush, restarts, CNP edits) is a new explicit human order per incident. k3d disposable-full for repro/validation per skill k3d-local-dev. Pre-merge live validation from here is a misroute — reroute to a lane.

Supersedes: `fix/cilium-gateway-upstream` (diagnosis closed L10, clusters torn down, 14-behind base) — continued here on current main, not rebased there.

## Objective

Restore the gateway-Envoy→pod TCP upstream leg so Gateway 503s clear, the Forgejo runner fetches tasks, the registry scans, `layer-05-apps` converges, and CI gates can run. Decide: targeted datapath fix (BPF/TPROXY/config) vs Cilium upgrade; land the fix with green L2+L3.

## Why

Blast radius is now PROVEN wider than one service (all CNP-independent, same leg):
- Gateway 503 global (forgejo + grafana), `upstream connect error ... connection timeout`, `cx_connect_fail` grows, `rq_success` 0 — pod SYN-ACKs, Envoy never ACKs.
- Runner daemon poll dead: `failed to fetch task: deadline exceeded` every 30s → all 13 PR-#285 gates stuck `Waiting to run` (CI fully stalled; `fj-ex rerun` re-queues into the same void).
- Registry scan dead: `registry.athanor.local:443` (.241) `dial tcp i/o timeout` → `ImageRepository/ImagePolicy portfolio-site` `InProgress` forever → `layer-05-apps` health-check timeout (5m) → Flux revision frozen (source already HAS the merge) → durable CNP converge blocked.
- Direct-to-pod works (API 200 via port-forward, kubelet/ClusterIP/SSH healthy under L4) — the app plane is fine; only the Envoy upstream leg is broken.
- Upstream: `cilium/cilium#49784` + `issuecomment-6583755313` (1.20.2 bisection: NOT a 1.20.3 regression) + `issuecomment-6584007872` (CNP-independence verdict, secondhand with permission).

## Specs

- S1: `curl -k https://forgejo.athanor.local/api/healthz` AND `https://grafana.athanor.local/api/health` return 200 via gateway (not direct-pod).
- S2: Runner `failed to fetch task` errors stop; queued jobs get picked up (PR checks leave `Waiting to run`).
- S3: `ImageRepository/ImagePolicy portfolio-site` reach `Ready=True` (registry scan completes).
- S4: `layer-05-apps` reports the post-#285 revision (no manual live patch needed; pod stays 1/1 across reconciles).
- S5: No change to allowed L3/L4 scope of any service CNP as a side effect (pure datapath/config/upgrade play).

## Tasks

- [x] T1 (confirm leg): VERIFICADO 2026-11-02 ~18:18Z en vivo. `curl -k https://forgejo.athanor.local/api/healthz` → 503 5s; grafana igual. Pod bc9zl 1/1 (10.42.52.17), CNP `forgejo-server-app-cnp` viva en L4 puro (regla ingress/world/host :3000 sin `rules:`), EndpointSlice `forgejo-forgejo-http-xttbx` ready:true/serving:true, Endpoints poblados. Envoy cluster `.../forgejo:forgejo-forgejo-http:3000` EDS SANO (endpoint healthy w1) pero `cx_connect_fail 19/19`, `rq_error 19`, `rq_success 0`; a nivel cluster `upstream_cx_connect_fail 46`, `connect_timeout 46`, `none_healthy 187`, `lb_healthy_panic 187`, `rq 503 233`, `init_fetch_timeout 1`, `membership_change 7`. BPF CT con entradas `ProxyRedirect Tx 0x00` rancias (src 10.42.61.59, IP de gateway anterior, expiries sin mover); curl fresco NO crea entrada CT nueva y `cilium-dbg monitor` durante el curl NO muestra ningún flow hacia 10.42.52.17:3000 → el SYN nunca sale de Envoy o cae antes del trace. Runner `forgejo-runner-5cb4f46f87-bd569` 1/1 repite `failed to fetch task: deadline exceeded` (S2 KO). `ImageRepository/ImagePolicy portfolio-site` Ready=False `dial tcp 192.168.100.241:443: i/o timeout` (S3 KO). `layer-05-apps` en revisión e8061e26 con health-check timeout esperando ImagePolicy/Repository `InProgress` (S4 KO). Diagnóstico: pierna gateway-Envoy→pod rota con EDS poblada y CNP L4 — CNP-independiente confirmado en vivo.
- [x] T2 (decide): matriz 2026-11-02 ~18:25Z. Dato nuevo que reordena H1/H2: EDS SANA (endpoint healthy) + `cx_connect_fail 19/19, rq_success 0` + `none_healthy 187/lb_healthy_panic 187` + monitor SIN flow al backend durante curl + CT sin entradas frescas → el SYN o no sale de Envoy o cae antes del trace; H1 (CT rancio) queda como contribuyente débil (las entradas rancias son de la IP de gateway anterior 10.42.61.59, hoy inexistente). H2 (reply/socket path hostNetwork+TPROXY, `enable-bpf-tproxy:true`, Envoy v1.38.6 hostNetwork:true) queda como hipótesis principal. H3 debilitada por bisección 1.20.2 negativa (rama hermana L8). Opciones: (B1) flush CT de la 4-tupla backend — blast radius mínimo, rollback N/A, valor diagnóstico alto aunque falle (confirma que el SYN no llega a BPF), pero es WRITE en vivo → requiere orden explícita; (B2) restart cilium-envoy — precedente NEGATIVO (L5 doc forgejo: el Envoy nuevo empeoró hasta Grafana), flap gateway-wide → solo con orden explícita y ventana; (B3) tweak `enable-bpf-tproxy`/host-routing — cluster-wide, exige prueba k3d primero, y el lane k3d NO programa VIP de Gateway (límite de fidelidad conocido) así que k3d NO puede validar este leg exacto, solo el diferencial pod→pod; (C) upgrade Cilium — bisección dice patch=higiene no cura; minor exige research + prueba, vía lenta, en paralelo con upstream #49784. RECOMENDACIÓN: (B1) primero por ser lo más angosto y reversible; (B2) solo si B1 negativo y con ventana; (C/B3) como track paralelo, no como fix inmediato. Sin writes hasta orden humana.
- [ ] T3 (implement): minimal change with L2+L3 scoped validation + base-integrity; k3d disposable-full first, prod only post-merge single-writer.
- [ ] T4 (verify S1-S4): gateway 200s, runner fetching, ImagePolicy Ready, layer-05-apps converged, gates runnable on a canary PR.
- [ ] T5 (close): upstream follow-up on #49784 with the fix + version; retire note; fresh-session review before any merge.

## Constraints

- Live node: reads (`kubectl`, `cilium-dbg`, `bpftool` dumps via human `doas`) freely; writes (flushes, restarts, applies) ONLY on explicit per-operation human order.
- Secrets: names only, never print values. Token ceremony stays human-mints/agent-never-sees.
- No L6 in CI; `forgejo` canonical remote; base integrity vs `forgejo/main` before push.
- Single-writer live: coordinate with any holder of a manual L4 window (today: `fix/forgejo-cnp-l4` session) before touching Cilium/Gateway infra.

## Log

L1: 2026-11-02 handoff — new branch `fix/gateway-envoy-repair` from `forgejo/main@e8061e26` (post-#285). Prior art: `odd/tasks/cilium-gateway-upstream.md` L1-L10 (H1/H2 proxy stall, k3d repro, bisection, CNP-independence) + `odd/tasks/forgejo-cnp-l4.md` L1-L13 (live triage, #285 merge e8061e26 via token-ceremony, runner/registry victims, holding-window state). Executor: open a NEW session in this worktree, read both docs + the #49784 thread, then T1.

L2: 2026-11-02 T2-matriz + T3-diagnóstico fino (~18:30Z, todo desde agente, cero writes en vivo). CORRECCIÓN a T1: `10.42.61.59` NO es IP rancia — es la IP viva de `cilium_host` (`ip addr show cilium_host` → `10.42.61.59/32`, hostNetwork, rutas host sanas: `10.42.0.0/16 via cilium_host`). Las entradas CT `ProxyRedirect Tx 0x00` son flujos TPROXY vivos de Envoy, no basura vieja. Deltas deterministas por curl (full metrics diff, 267 líneas): 1 curl → 503/5.0s = `upstream_cx_connect_fail +1` (59), `connect_timeout +1` (59), `destroy_local +1` (60), `http1_total +1` (60), `rq 503 +1` (247). Monitor filtrado por backend durante curl: SYN identidad ingress src .61.59 → endpoint 471 → pod; SYN-ACK pod → stack (`-> 0:`); Envoy jamás ACKea; retransmite 1 SYN, mismo destino; curl muere en 503. Kernel conntrack: 0 `SYN_SENT` (coherente con NOTRACK en estos flujos, verificado en doc hermana); los `TIME_WAIT [ASSURED] mark=0` son kubelet probes desde host-netns (src=cilium_host por selección de ruta), NO Envoy — no contradicen `rq_success 0`. EDS sana (endpoint healthy w1), CNP L4 pura, slice ready/serving. Aislamiento final: el SYN-ACK se pierde entre stack del host y el socket TPROXY de Envoy (demux por mark/socket). Writes evaluados y DESCARTADOS con razón: (B1) flush CT — el CT no es el problema (los flujos frescos sí crean entradas y atraviesan BPF en ambas direcciones); flush total = blip cluster-wide sin ganancia esperada; (B2) restart envoy — Envoy emite el SYN bien + precedente negativo L5. Siguiente: batch root R0–R5 (solo lecturas, humano ejecuta). Side-finding fuera de S-scope (no perseguir aquí): blackbox-exporter (EP933, 10.42.17.23) con egress DENY (`match none`) hacia forgejo:3000 — anotar para follow-up. Coordinación single-writer: lecturas no la requieren; cualquier futuro restart/apply exige orden explícita + coordinar con holder de `fix/forgejo-cnp-l4`.

L3: 2026-11-02 batch root R0–R5 ejecutado por el humano (shell NO-root → R1/R3–R5 no concluyentes, ver abajo). R0 CONFIRMA a nivel kernel: `SYN-SENT 10.42.61.59:49116 → 10.42.52.17:3000` + `gw:503 5.003s` — el socket existe, el SYN sale, el SYN-ACK jamás llega al socket. R2 (`ip rule`, sí legible sin root): marcas 0x80000→main/default/unreachable presentes + tablas 2004/2005 (0x200/0xa00) + lookup 52 — base de policy routing presente. R1 (`iptables-save -t mangle`) VACÍO, R3/R5 (`bpftool`) VACÍOS, R4 (`dmesg`) sin líneas: los tres exigen root y el shell era no-root → NO es evidencia de reglas ausentes, hay que repetir con `doas`. rp_filter=0 en todo (all/default/eth0/cilium_host/lo, leído vía pod hostNetwork) → descartado como causa. `cilium-dbg status`: KPR True direct-routing, Routing Native/Host-BPF, TCX, BPF masq — estándar. Diagnóstico vigente: socket TPROXY/ingress clavado en SYN-SENT con reply probado hasta el stack. Siguiente: batch doas mínimo (mangle + raw/NOTRACK + bpf maps + route table 52).
