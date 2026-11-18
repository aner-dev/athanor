# Cilium Issues Index — standing reference

One page: every Cilium issue this repo has touched, with the local verdict.
Open/actionable first; ruled-out collapsed to one-liners (complete, no noise).
Source of truth is the linked file, not this table. Live states verified
2026-11-13 (UTC); historical verdicts carry their own dates.

## Live now: FQDN egress blackhole (the open incident)

`CiliumFqdnProxySilent` **firing** since 2026-11-13T14:30Z, `CiliumFqdnCanaryStale`
**firing** (absent arm), `CiliumFqdnCacheDrained` inactive. Canary CronJob
`ddns-updater */5` failing continuously; FQDN cache empty; redirect installs
but the proxy stays mute (EAI_AGAIN) with `xt_TPROXY` loaded AND with
`accept_local=1` on 69 `lxc*` (two 3.5-min canaries, 2026-11-13). Rule:
`infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/fqdn-egress-rules.yaml`
(VMRule `cilium-fqdn-egress-alerts`, kube-system, operational). Standard:
ADR-122 (DNS-only `rules.dns` + `toFQDNs`, `rules.http` out, green-canary gate).
Upstream report drafted but PARKED (operator boundary: Cilium ignores
AI-written issues, operator won't file manually).

## Pending (NOT FILED): el hand-off pod→proxy L7 — evidencia cerrada 2026-11-15

El paquete está completo y **no se posteó**: Cilium no procesa issues generados
por IA y el operador no escribe uno a mano (regla vigente desde 2026-11-07). Este
bloque existe para que el posteo humano, si ocurre, no requiera reconstruir nada.

**Mecanismo, medido en el nodo vivo (no inferido):**

1. Un pod abre conexión al VIP del Gateway. `cilium-dbg monitor --type trace`
   muestra el SYN decorado `-> proxy port <n>` — **el datapath sí intenta
   redirigir**.
2. `iptables -t mangle -L CILIUM_PRE_mangle -v` alrededor de la probe: la regla
   `TPROXY ... mark 0x4390200` **dispara** (delta 7 en la probe fallida; 0 con el
   control a `quay.io`). La ruta `fwmark 0x200 → table 2004 → local default lo`
   existe y `ss` muestra a Envoy **LISTEN** en `127.0.0.1:<proxy-port>`.
3. El flujo **no completa**: sin RST, sin `downstream_cx_total`, con la política
   permitiendo. **NO citar `transparent=null` como causa**: refutado el 2026-11-16
   (lectura de source + medición del nodo) — ningún camino de código de Cilium setea
   `Listener.transparent`, `IP_TRANSPARENT` lo aplica incondicionalmente el filtro
   `cilium.bpf_metadata` en `STATE_PREBIND`, y el nodo tiene 4 listeners de loopback
   con `transparent` y `fwmark:0xa00/0xb00`. Hipótesis líder: validación de marca /
   ruta de respuesta (`src_valid_mark=1` por Tailscale, `rp_filter=0`), familia del
   mark clobber del 2026-11-06.
4. Contadores del cluster upstream de Envoy **planos** (84→84) durante la probe
   fallida: el hand-off muere antes del upstream, así que no es un stall de Envoy.

**Contrapruebas que acotan el alcance:**

- clientes del **host**: 200 en ~11 ms contra el mismo VIP;
- pod → **ClusterIP** (L4): 200 — el path BPF LB funciona;
- pod → frontend con backend **pod IP** (`.241:9444`): el hand-off de socket LB
  completa y después decide la política (fail-closed, no blackhole).

**Los cuatro valores que no son el fix** (probados y retirados):
`socketLB.hostNamespaceOnly` (hard-codeado por el chart con `gatewayAPI.enabled`),
el mismo par en `extraConfig` (rompe el release: clave duplicada),
`bpf-lb-sock-hostns-only: false` vía postRenderers (aplica, cubre pods, el
síntoma persiste) y `enable-bpf-tproxy: true` (`EnableBPFTProxy: true`, el síntoma
persiste y el ingress se cae). PRs `#469`, `#487`, `#491`, `#505`, retirados en
`#517`.

**Impacto medido, y por qué no es un problema por app (2026-11-15).** Tres
workloads **independientes**, con CNPs propias y ninguna configuración en común,
fallan igual sobre `toFQDNs` mientras las lanes `toEndpoints` funcionan:

| Workload | Destino | Firma |
| --- | --- | --- |
| `lidarr` | `api.lidarr.audio:443` | lookup 503 |
| `prowlarr` | `indexers.prowlarr.com` | ídem |
| `beets` (no es un servarr) | `musicbrainz.org:443` | `ConnectionError … [Errno 113] Host is unreachable` |

La firma del tercero **desambigua el modo de falla y no es un timeout**: `113
EHOSTUNREACH` es el veredicto de **deny** aflorando a la aplicación, es decir el IP
destino no tiene identidad en el ipcache porque el mapeo nombre→IP nunca se
aprendió — el proxy FQDN no vio la consulta (`received = 0`). Es una falla
**distinta en manifestación** de la del Gateway (que es silencio: consume el flujo
sin RST y sin contadores): misma raíz (el proxy no recibe), distinta superficie.

Consecuencia para la aceptación: `fqdn cache list` no vacía y `rule=forwarded > 0`
son necesarias y **no suficientes**; la primera condición sigue siendo
`received > 0` con el proxy enganchado, y después una prueba a nivel workload
(p. ej. el lookup de Lidarr pasando de 503 a 200) como segunda opinión
independiente de la métrica interna.

**Firma para buscar/issues relacionados:** `pod` + Gateway API L7 + timeout +
TPROXY contando + `downstream_cx_total` sin
moverse. El único issue con firma exacta (`#49962`) está **cerrado como
`not_planned` desde 2026-11-12** (verificado por API el 2026-11-16): un solo
comentario, del bot, por faltar la plantilla. Sin diagnóstico de maintainer y sin
fix — no hay destino de escalada abierto.

## Open upstream (ours, with local position)

| Upstream | Signature | Local verdict |
| --- | --- | --- |
| `cilium/cilium#49297` | Every HTTPRoute 403, monitor `verdict Denied`, identity 8→2 | Open; workaround landed (world+ingress peers), revert gated on closed+live+probe. `docs/guides/cilium-options.md:69` |
| `#49434` | Duplicate xDS cluster name drops whole CEC, Gateway stays `Programmed=True` | Filed, contested upstream; local CEC-ingestion lane fixed it. `docs/til/2026-10-17-cilium-cec-duplicate-resource-name-drop.md:1` |
| `#49784` | Envoy→pod L7 SYN stalls, `cx_connect_fail` grows, L4 fine | Ours, open; two host root causes found+fixed (`ip rule` prio 9, pre-mangle guard). `docs/research/postmortem-2026-11-06-gateway-mark-clobber.md:12` |
| `#49872` (PR) | One-line exclusion of `-m socket --transparent` mark clobber + test | Ours, OPEN, out of draft; reply `issuecomment-6691726517` posted; cron guard deployed instead. Same postmortem `:186` |
| `#49962` | pod→Gateway L7: backend `127.0.0.1:<proxy-port>` unreachable, `upstream_cx_total 0` | Ours, **CLOSED `not_planned`** 2026-11-12 (1 bot comment, template only; no maintainer diagnosis, no fix). Sin destino de escalada abierto; evidencia parkeada abajo. `docs/research/gateway-l7-issues-state.md:18` |
| `tailscale/tailscale#19796` | Tailscale sets `src_valid_mark=1` globally; Cilium mark rewrite ⇒ silent martian drop | Open, acknowledged upstream; local fix = pre-mangle guard. Same postmortem `:165` |
| `cilium-cli#3333` | `connectivity test --junit-file` malformed XML | Ours, filed 2026-11-03; no local dependency. `odd/tasks/cilium-update.md:46` |
| local-only ARP silence | LB VIPs `.240–.244` silent from node vantage only | Watch proven post-#201; narrowed to node-vantage prober (T1 laptop arping 5/5); T2/T3 parked. `odd/tasks/cilium-l2-vip-silence.md:5` |

## Open upstream (family cited for the FQDN incident)

| Upstream | Why it matters here |
| --- | --- |
| `#48706` + `#46260` + `#47591` + `#46284` | `src_valid_mark=1` ∧ `accept_local=0` + EAI_AGAIN, fixed by `accept_local` on k3s single-node. **Refuted on this node** 2026-11-13 (B0 canary red). `odd/tasks/fqdn-egress-recovery.md` L5/L6 |
| `#46422` | Same `0x80b00`/`0xa00` mark, missing egress-proxy route. Precedent → ADR-110 instance 1. `docs/adr/110-host-level-datapath-state-outside-gitops.md:25` |
| `#16166` / `#12855` | Netfilter-interop umbrella; Cilium removing iptables. Retirement triggers for both host-state instances. ADR-110 `:178` |

## Ruled out (one line each, do not reopen without new evidence)

- `#43130` TLS secret-sync race — fixed in 1.20.x, live sync healthy. `odd/tasks/fix-gateway-403.md:288`
- `#35559`+`#30510`+`#32592` Envoy 503/hostNetwork hairpin — H1 `hostLegacyRouting:true` measured zero-effect, reverted. `docs/research/postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md:33`
- `#39531`/`#44187`/`#47400` L7LB same-pod class — scoping citations for #49962, not our defect. Same postmortem `:5`
- `#49383`/`#49568` 1.20.4 xDS/BackendTLSPolicy — 1.20.4 changed nothing live. `odd/tasks/cilium-update.md:45`
- `#44982` WireGuard-netdev VIP blackhole — pre-Envoy signature, bounds `bpf.tproxy` risk only. `docs/guides/cilium-options.md:40`
- `#45913` (fixed by `#44889`) TLS-passthrough port bind — superseded premise; hostNetwork rejected in ADR-083. `docs/adr/083-node-local-consumption-via-clusterip.md:110`
- `#38223`/`#40735` L2 announcements stop — comparators only; real cause was liveness-lease race. `docs/til/2026-10-29-cilium-l2-announcer-silent-after-reboot.md:91`
- `#48016` agent fatal on kernel 7.2 — resolved via Cilium ≥1.20.2/kernel hold. `odd/tasks/fix-cilium-probe.md:10`

## Constraints and decoders (not defects)

- `#19956` CNP peer AND/OR ambiguity → separate peers per requirement. `design-cilium-policy` skill `:103`
- `#33155` (PR `#46473`) `enable-ipv6=false` → Hubble L3 noise, expected. `docs/til/2026-10-16-hubble-ipv6-unsupported-l3-noise.md:17`
- PR `#31503`/`#47164`: `127.0.0.1:<port>` = decoded Envoy proxy port, not routable DNAT. `docs/research/cilium-dbg-debugging-atlas.draft.md:38`
- `#43656` CLOSED `not_planned` — provenance citation for the policy skill. `odd/tasks/refine-cilium-skills.md:47`
- `#41979`, `cilium-cli#399` — k3d-lane environment notes, not failures. `k3d-local-dev` skill `:44`

## Where the record lives

Decisions: ADR-122 (FQDN standard), ADR-110 (host state outside GitOps),
ADR-083 (no hostNetwork), ADR-053/055 (lifecycle/governance). Evidence:
`odd/tasks/fqdn-egress-recovery.md` L1–L8, `odd/tasks/fqdn-egress-observability.md:55`
(alert firing log), TILs 2026-11-13 (standalone-ROI, B0-refuted). Live signal:
VMRule `cilium-fqdn-egress-alerts` + canary CronJob (both #439).
