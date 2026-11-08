# feat/l7-testing — Gateway L7 traffic pipeline (sub-rama de testing infra)

Status: Active — Date: 2026-11-06
Branch `feat/l7-testing` (private, base `forgejo/main@799f571b`)

## Objective

Sub-rama `gateway L7 traffic pipeline` de la testing infra del homelab:
probar todos los HTTPS del Gateway/Envoy. Nace del arco Gateway 503/5s
(mark clobber, PR #308): esa clase de falla es invisible para el pipeline
actual (L1-L4 + dry-run no miden comportamiento).

## Why

`rg 'kind: (Gateway|HTTPRoute|TCPRoute)'` → 29 archivos, cero tests L7
(`rg -l -i 'gateway|envoy|https|synsack' tests/` solo hits incidentales).
`scripts/diag-gateway-synsack.sh` es instrumento manual, no harness.
La guía de testing deja las filas L6 en `planned` y el substitute pre-merge
no mide comportamiento. La racionalización ODD vive en la sesión anterior;
los cambios viven acá.

## Scope

- In: inventario Gateway completo (routes + backendRefs + TLS), `backends
  hierarchy reference.md`, lane verdict, pipeline L7 (diseño + implement),
  mirror Engram.
- Out: tocar Gateways/routes/backends productivos (solo lectura hasta que el
  pipeline lo exija); pushear (decisión humana); merge (humano); postear a
  upstream.

## Specs

- **S1** (operator): "tenemos un testing infra para testear todos los https del gateway envoy?"
- **S2** (operator): "desde este issue me gustaria mejorar lo mas posible la 'testing infrastrcutre' del homelab, y espeicifcamente usar este worktree para la 'gateway L7 traffic pipeline' sub-rama de esa 'testing ingra' ."
- **S3** (operator): "tenia pensado racionalizar el ODD aca pero crear un nuevo 'wts -c feat/l7-testing --base forgejo/main' para los actual changes."
- **S4** (operator): "estas de acuerdo? que informacion necesitariamos recolectar y 'curar' primero? mi config y contexto personal y del repo? explorers en internet?"
- **S5** (operator): "podes analizar todos los HTTPRoute backends y crear una 'backends hierarchy reference.md' con el rationale de jerarquia?"
- **S6** (operator): "no leo nada de TLS mode route. falta solo eso y podes crear el 'wt switch --create' y odd commit?"

## Lane

A) pre-merge en k3d (lane `disposable-full`, repro 503/5s) — decidido por el
operador 2026-11-06. Gap conocido: k3d no tiene Tailscale → inyectar
`src_valid_mark=1` + sockets transparentes a mano. B) queda como slice 2.

## Tasks

- [x] T1 (track): este documento + worktree (commit #1).
- [x] T2 (inventory 100%): 2 Gateways `Terminate` (external
  `athanor-public-wildcard-tls`, internal `athanor-internal-wildcard-tls`).
  Attach: todo a internal-gateway/websecure SALVO `personal-external`,
  `headscale-external`, `portfolio-external` → external-gateway. TCP:
  ntfy-ui → internal/ntfy-tls:9444 → `ntfy:8443`; forgejo-ssh → internal
  (`:2222`) → `forgejo-forgejo-ssh:2222`. Backends (host → svc:port):
  forgejo+registry → `forgejo-forgejo-http:3000`; grafana →
  `grafana-grafana:80`; flux → `flux-system-flux-operator:9080`;
  longhorn → `longhorn-frontend:80`; bao → `openbao-openbao:8200`;
  hubble → `hubble-ui:80`; ntfy → `ntfy:8080`; linkding → `linkding:9090`;
  blocky(+ui) → `blocky:4000`; rustfs → `rustfs-console:9001`;
  vm → `vmsingle-athanor-metrics-db:8428` + `vmagent-vmagent:8429`;
  atuin → `atuin:8888`; headscale → `headscale:8080`;
  headplane → `headplane-headplane:3000`; portfolio/personal-site →
  `*:8080` (ambas gateways). Evidencia: `rg kind: Gateway|HTTPRoute|TCPRoute` (29 files).
- [x] T3 (coord): veredicto SIBLING, no stack. `feat/testing` (`9c05a52b`)
  es lane docs-only que construye `docs/testing/**` (doctrina: validation,
  disposable-k3d, post-reconcile, security-cadence). Cero overlap de
  archivos con este track (`docs/guides/` + scripts/tests). T6 consume su
  `disposable-k3d.md` como input de lane; coordinación = leerlo, no mergear
  tracks.
- [x] T4 (lane): A/B/C cerrado con el operador. P1=A (k3d, ver `## Lane`); P2+P3 delegadas al agente y resueltas en L3. Evidencia: L3.
- [x] T5 (hierarchy-ref): `docs/guides/gateway-backends-hierarchy.md`
  (`docs/guides/` = reference descriptiva según `docs/README.md`; índice
  `docs/guides/README.md` actualizado; sin `docs/<dir>` nuevo). Contenido: 4
  capas (GatewayClass→Gateway→Route→Service), 2 Gateways con listeners/TLS/
  allowedRoutes, mapa completo hostname→route→backend (18 internos + 3 hosts
  externos + 2 TCP), rationale (TLS en listener no en route; backends
  same-namespace ⇒ 1 solo ReferenceGrant; dos dominios = frontera de confianza;
  sin CiliumEnvoyConfig), y 3 anomalías observadas sin autorización de fix
  (blocky duplicado, `atuin.homelab.local` outlier, externos sin redirect 80→443).
- [x] T6a (diseño, cubre S1+S2): pipeline en 3 partes — inventario estructural
  offline (CI-capable), repro de datapath en k3d (lane A), señal de paging de
  nodo. Racional y límites en `## Design` abajo.
- [x] T6b (inventario, cubre S1+S2): `scripts/check-gateway-l7-map.py` +
  `tests/gateway-l7/expected-routes.yaml` (25 records derivados de los
  manifiestos) + `tests/gateway-l7/test-check-gateway-l7-map.sh`. Evidencia:
  RED `PASS 0 / FAIL 9` (checker ausente) → GREEN `PASS 9 / FAIL 0`; repo real
  `OK new=0 missing=0 changed=0 duplicate=0 allowed=1` (allowance = blocky
  duplicado). Commit `33c9ba13`.
- [x] T6c (paging, cubre S2+T7): `scripts/check-gateway-martians.sh` (lee
  `in_martian_src` de `/proc/net/stat/rt_cache` como delta + `src_valid_mark`;
  4 estados HEALTHY/LATENT/ACTIVE/UNDETERMINED; report-only, sin privilegios,
  NUNCA blackbox VIP) + `tests/scripts/test-check-gateway-martians.sh` +
  `scripts/cron/gateway-martians.cron` + task `check:gateway-martians`.
  Evidencia: RED exit 127 (watcher ausente) → GREEN `PASS 11 / FAIL 0`;
  shellcheck limpio. Commit `44e7b65a`.
- [x] T6d (repro datapath, cubre S2): `scripts/gateway-l7-k3d-repro.sh`
  (baseline → inject `src_valid_mark=1` → repro → guarda → revert) + fixtures
  `tests/gateway-l7/k3d/` (Gateway/HTTPRoute/backend/client propios, cero
  referencias a prod) + `tests/gateway-l7/test-verdict.sh`. Evidencia: RED
  `PASS 0 / FAIL 13` → GREEN `PASS 13 / FAIL 0`; `preflight` corre y reporta;
  fixtures válidos `Summary: 6 resources ... Valid: 6, Invalid: 0, Skipped: 0`
  contra los schemas vendorizados de Gateway API; shellcheck limpio. Paridad:
  `mise/tasks/k3d/up` 1.20.3 → 1.20.4 (el pin vivo). Commit `dc290fc7`.
- [x] T6e (veredicto en k3d): **REPRODUCIDO Y LIMPIADO** en el cluster
  disposable con Cilium 1.20.4 (socket rootful arrancado por el humano). A/B de
  4 patas, un comando (`scripts/gateway-l7-k3d-repro.sh mechanism`): svm=0 +
  transparente + mark → conecta, Δ0; **svm=1 misma socket → timeout, Δ martians
  +7**; svm=1 + guarda angosta → conecta, Δ0; svm=1 socket **plain** → conecta
  (prueba que la propiedad requerida es la transparencia, no el mark solo).
  Probador: `tests/gateway-l7/datapath-probe.py` corriendo en el netns del nodo
  k3d (donde viven las cadenas y reglas de Cilium).
- [x] T9 (cerrado 2026-11-06 como limitación aceptada, cubre S1+S2 por alcance decidido): la **superficie HTTP no se persigue en k3d**. Veredicto: over-engineering para este lane. La mecánica (A/B 4 patas de T6e: reproduce con svm=1 transparente+mark → timeout Δ martians; limpia con guarda; control plain conecta) es lo que el lane pre-merge puede ownear; el código 503 se afirma contra el nodo real, donde el ingress ya funciona. Perseguir el 503 en k3d/single-node es debuggear plumbing de Cilium 1.20.4 (Service NodePort ⇒ sin entrada BPF `l7-load-balancer`, ClusterIP non-routable, nodePort RST; `hostNetwork.enabled=false` no materializa Envoy; `service.type: LoadBalancer` no aplicó en hostNetwork mode; LB IP sin L2 announcement no hace ARP), no la clase mark-clobber — y la traducción timeout→503 de Envoy es comportamiento upstream, no código nuestro. La ruta CiliumEnvoyConfig queda registrada como divergencia explícita rechazada: cambiaría el sujeto de "Gateway L7" sin probarlo. Evidencia previa preservada: `cilium-dbg bpf lb list` (sin flag L7), listener `127.0.0.1:19801` presente, TPROXY instalado (mark 0x594d0200). Decisión del operador 2026-11-06: "hagamos la implementacion mas optima posible, cual es el scope ideal? probar el 503 observado? si es así, hagamoslo. Si es over-engineering descartalo" → alcance ideal = cerrar acá.

- [x] T7 (memory): recall hecho. Constraints para T6: obs 1410 — paging
  futuro = node-watcher o scrape Envoy `:9964`, NUNCA blackbox VIP probe
  (arquitecturalmente ciega al L7). Precaución: obs 1420 — runner CI con
  flakiness reciente (:443 timeouts); la sesión fresca verifica salud del
  runner antes de apoyarse en CI.
- [ ] T8 (skill-gap, este track): regla naming-authority ya aplicada
  (`branch-worktree-naming.md` + `AGENTS.md`); queda como evidencia, no
  re-trabajar.

## Design — Gateway L7 traffic pipeline

Probado: el 503/5s vive por debajo de todo objeto que L1-L4 validan, así que
ningún gate de manifests lo ve. La pipeline cubre el hueco en tres partes, cada
una con un costo y una promesa distintos:

| Parte | Pregunta | Corre en | Puede ser gate |
|---|---|---|---|
| Inventario estructural (`check-gateway-l7-map.py`) | ¿Cada route sigue colgando del listener y del backend que el inventario pinea, y reclama el hostname una sola vez? (No resuelve Services: un backend pineado pero inexistente pasa — es un gate de drift y duplicados, no de existencia) | workstation / CI, offline | sí (determinista, sin cluster) |
| Repro de datapath (`gateway-l7-k3d-repro.sh`) | ¿La lane L7 sobrevive el mark clobber? | k3d disposable-full (lane A) | no: pre-merge manual |
| Señal de paging (`check-gateway-martians.sh`) | ¿Producción está dropeando replies de Envoy ahora? | workstation cron | no: watcher report-only |

Decisiones que sostienen el diseño:

1. **El veredicto del repro se niega a mentir.** Un 503 se declara "reproducido"
   solo si (a) el contador de kernel se movió, (b) el trigger estaba puesto y
   (c) falló lento. Un 4xx rápido, o un 503 con cero martians, es otro bug y se
   reporta `inconclusive`. Eso está cubierto por test offline (13 casos) porque
   el cluster no existe en CI.
2. **La señal de paging es de nodo, nunca un probe blackbox del VIP** (obs 1410,
   T7). Un probe al VIP no distingue una respuesta L7 de una L4 y por eso la
   clase entera le es invisible. `in_martian_src` es el único contador que se
   movió 1:1 en el incidente.
3. **Delta, no absoluto.** El contador es acumulativo por CPU y puede tener
   historia (192 martians en esta workstation antes de empezar): se mide delta
   entre dos lecturas, con el índice de columna tomado del header (en este
   kernel `in_martian_src` es la columna 8, no la 5) y valores hex parseados.
4. **Paridad de versión o no vale.** El lane instala el mismo Cilium que el pin
   vivo (1.20.4); validar otro datapath prueba el datapath equivocado. Costo
   declarado: el baseline de `cilium connectivity test` (77/79) se midió en
   1.20.3 y queda sin re-medir en este pin.
5. **Los fixtures no tocan producción.** Gateway/HTTPRoute/backend/client son
   propios, en su namespace, y este directorio no está en ninguna Kustomization:
   Flux nunca los ve.

Presupuesto de review: 3 commits de unidad (`33c9ba13`, `44e7b65a`, `dc290fc7`)
y ~1591 líneas de proceso nuevas contadas en archivos; el commit más grande, el
inventario, son 875 líneas (449 del checker incluyen un parser YAML mínimo
porque PyYAML no es importable acá — riesgo de review: ese parser es el punto
frágil, no la lógica de diff). Acumulado de la rama: 2530 líneas autoradas en 19
commits desde `main`. Delivery: **propiedad del operador** (esta sesión tiene
prohibido push/PR/merge), así que no se aplica estrategia de chain acá: los
límites de slice son los commits de arriba, en orden.

## Log

L1: 2026-11-06 — "ok, listos para el 'wt remove'? tenemos un testing infra para testear todos los https del gateway envoy? desde este issue me gustaria mejorar lo mas posible la 'testing infrastrcutre' del homelab, y espeicifcamente usar este worktree para la 'gateway L7 traffic pipeline' sub-rama de esa 'testing ingra' ."
L2: 2026-11-06 — Sesión anterior: acuerdo con split (racionalizar allá, cambios acá), nombre propuesto `test/gateway-l7-pipeline` vs `feat/l7-testing` del operador (sin cerrar), A/B/C abierta. Worktree creado `wt switch --create feat/l7-testing --base forgejo/main` (private, base `799f571b` post-#308). TLS verificado en listeners (Terminate ambos), no en routes — el operador tenía razón.
L3: 2026-11-06 — Operador: P1=A, P2+P3 decisión agente. P2: `docs/guides/` (ver arriba). P3: se KEEPEA `feat/l7-testing` — renombrar post-creación desyncroniza dir worktrunk (`wt remove` es humano-only, no puedo recrear); el fix real es que el agente proponga el nombre ANTES de crear (skill ya enmendada). Rama sigue private, sin pushear.
L4: 2026-11-06 — T2/T3/T7 curación pre-ejecución cerrada en esta sesión (lecturas + rg, sin writes fuera del doc). T5/T6 quedan para sesión fresca como se acordó.
L5: 2026-11-06 — Sesión fresca autorizada por el operador con instrucción explícita: "T5: write the backends hierarchy reference at docs/guides/ … Record the file path in the feature doc."; "T6: design + implement the Gateway L7 traffic pipeline per lane A: reproduce the 503/5s class in k3d (Cilium 1.20.4 parity; inject net.ipv4.conf.all.src_valid_mark=1 + transparent test sockets, since k3d has no Tailscale)"; "HARD CONSTRAINTS (Engram obs 1410): the paging signal is a node-level watcher or an Envoy :9964 scrape — NEVER a blackbox VIP probe"; "Check CI runner health first (recent :443 flakiness, obs 1420); if unhealthy, report it and continue with local checks only"; "NO push, NO PR, NO merge — the human owns delivery. No secret values, names and refs only. Scope: no changes to live Gateways/routes/backends, no edits under docs/testing/**". El operador además marcó T1-T4 y T7-T8 como DONE (T4 = decisión de lane ya registrada en L3).
L6: 2026-11-06 — Corpus: doc vivo verificado contra `forgejo/main@799f571b`. Hallazgos nuevos de la sesión fresca: (a) el pin vivo de Cilium es **chart 1.20.4** (`infrastructure/controllers/core/networking/cilium/base/repository-oci.yaml:10`), mientras `.agents/skills/k3d-local-dev/SKILL.md` instruye 1.20.3 — la lane exige paridad con el pin vivo ⇒ T6 fija 1.20.4 y la skill se corrige; (b) `envoyConfig.enabled: false` (`.../cilium/base/helm-release.yaml:279`) y cero `:9964`/ServiceMonitor de Envoy en el repo ⇒ el scrape de Envoy no es una señal disponible hoy, la señal accionable es el watcher de nodo; (c) CI: `:443` responde 200 y el runner vivo toma tareas, pero los últimos runs completados están rojos en TODOS los jobs — incluidos los triviales (Branch name) y los SIGNAL — firma de run que no corrió un check; la API de Forgejo devuelve timestamps `null`, así que la duración no es medible desde acá ⇒ CI declarada NO CONFIABLE para esta lane (detalle en T6).
L7: 2026-11-06 — Ejecución de T5 y T6 en sesión fresca. **CI declarada NO CONFIABLE para esta lane** (no se apoyó nada en CI): `gt-forgejo doctor` → `:443` HTTP 200 y el runner vivo toma tareas (log `received task ... git clone`), pero los últimos runs completados están rojos en TODOS los jobs, incluidos los triviales (`Branch name (GATE)`) y los SIGNAL, que es la firma de un job que no llegó a correr un check; la API de Forgejo devuelve `created_at`/`started_at`/`completed_at` en `null`, así que la duración no es medible desde acá y la línea exacta del fallo no se pudo leer (`fj-ex` arma la URL con el índice de lista y recibe 404). Consecuencia: todas las verificaciones de esta sesión son locales. **T6e bloqueado por runtime**: el probe de cgroup del skill falla (`/sys/fs/cgroup` no escribible para `aner`), `/run/podman` es 0700 root, y el host es OpenRC sin sesión systemd ⇒ no hay delegación posible sin acción humana privilegiada. `preflight` corre completo y lo reporta con la receta. Lo que sí quedó probado offline: veredicto 13/13, inventario 9/9 + repo real limpio, watcher 11/11, fixtures 6/6 válidos contra schemas vendorizados, shellcheck limpio en 4 scripts. Delivery sin tocar: rama private, sin push, sin PR, sin merge (propiedad del operador).
L8: 2026-11-06 — Verificación independiente (read-only, gentle-ai-verify) de los 5 commits: **sin bloqueantes, 3 advisories**. (1) cerró con `tests/scripts/test-k3d-cilium-parity.sh` (nada assertaba paridad del pin Cilium contra `repository-oci.yaml` ⇒ riesgo item 6 real; ahora falla ruidoso si el parse desaparece en vez de skipear); (2) cerrado en la suite del watcher — ACTIVE→ACTIVE steady no se asertaba, un defecto de cron que re-alertara en cada corrida de tormenta sostenida habría quedado verde (caso nuevo, `PASS 12 / FAIL 0`); (3) era defecto de *claim*, no de código: ambos docs decían que el gate de inventario prueba que el `service:port` existe, y no: diffea contra el inventario pineado, así que detecta drift/duplicados/huérfanos y un backend inexistente pero pineado pasa — corregido en los dos textos. El verificador midió además que los dos lectores de `in_martian_src` (watcher y repro) coinciden exactamente contra el `/proc` real (2789 = 2789, columna derivada del header, no hardcodeada) y que el live watcher reporta LATENT (`src_valid_mark=1`, delta 0) en esta workstation. Commit `e30e8f04`.
L9: 2026-11-06 — T6e ejecutado con el socket rootful que arrancó el operador (`doas rc-service podman-rootful-k3d start`; `DOCKER_HOST=unix:///run/podman-rootful/podman.sock`). Cluster en 11s, Cilium 1.20.4 + KPR. La clase **reproduce en k3d**: A/B de 4 patas con `mechanism` (svm=0 transparente conecta Δ0 / svm=1 transparente **timeout Δ+7** / svm=1+guarda conecta Δ0 / svm=1 plain conecta) — mismo resultado que el nodo de producción el 2026-11-06. En el camino, hallazgos que quedan como evidencia: (1) los CRDs vendorizados de Gateway API requieren `--server-side` (client-side revienta por annotations > 262144 bytes); (2) `cilium install` no habilita Gateway API: hay que `cilium upgrade --set gatewayAPI.enabled=true` y reiniciar agent+operator, si no el Gateway queda "Waiting for controller"; (3) `cilium install` se niega a reusar un release existente ⇒ `upgrade`; (4) el Gateway necesita `spec.infrastructure.labels` para que el Service generado caiga en el pool de LB IPAM y en la política L2 (mecanismo que usa producción); (5) `podman` remoto necesita `--url`, no `DOCKER_HOST` — bug real del script, corregido; (6) LB IPAM v2 usa `spec.blocks`, no `spec.cidrs`; (7) **la superficie HTTP no rutea** en hostNetwork Gateway mode: Service tipo NodePort ⇒ Cilium descarta la entrada `l7-load-balancer` (sin proxy port, sin backend), ClusterIP non-routable, nodePort RST, y el listener de Envoy (`127.0.0.1:19801`) no recibe nada aunque el TPROXY esté instalado. Abierto como T9. El lane no miente: `mechanism` prueba la mecánica, `baseline/repro/guard` siguen ahí y fallan por la razón documentada.
L10: 2026-11-06 — Operador: "hagamos la implementacion mas optima posible, cual es el scope ideal? probar el 503 observado? si es así, hagamoslo. Si es over-engineering descartalo". Decisión: over-engineering — T9 se cierra como limitación aceptada (ver línea T9). El lane pre-merge ownea la mecánica; el 503 se afirma contra el nodo real. Sin cluster nuevo, sin ingress sintético, sin CEC silencioso.
L11: 2026-11-07 — Lane re-ejecutado con el socket rootful del humano (`doas rc-service podman-rootful-k3d start`). Mechanism 4/4 PASS en cluster fresco (svm=0 transparent conecta Δ0 / svm=1 transparent timeout Δ+5 / svm=1+guarda conecta Δ0 / svm=1 plain conecta): la clase se reproduce y se limpia en un segundo cluster independiente. Hallazgos: (a) `mise run k3d:up` no espera a Cilium — el primer `apply` falla en CRDs propias aun no instaladas; `cilium status --wait` antes de `apply` lo resuelve (queda solo el wart de (b)). (b) `CiliumGatewayClassConfig` (05-gatewayclass.yaml) no tiene CRD sin `gatewayAPI.enabled=true`, y habilitarlo rompe el agente: `cilium upgrade --set gatewayAPI.enabled=true --wait` deja agent Init:CrashLoop + operator CrashLoop (`gateway API CRD discovery timed out`) y reescribe `k8sServiceHost/Port` a `0.0.0.0:35139` (el install pineaba `127.0.0.1:6443`); el rollback a `false` también falla el `--wait` (10 min quemados por intento) y el cluster queda wedged — hubo que borrar y recrear. No se persigue: es la superficie HTTP que T9 declaró fuera de alcance; el Gateway queda `Waiting for controller` y el mechanism no lo necesita. (c) bug de lane en `cmd_apply`: un fixture decorativo fallido aborta (set -e) antes de los `wait`, así que `mechanism` corre contra pods sin IP (`no_backend`); workaround usado: `wait Available` manual antes de `mechanism`. Fix propuesto NO aplicado (pendiente de autorización): apply tolerante solo al error `CiliumGatewayClassConfig` + `Programmed`-wait condicional a ese CRD. Cluster `feat-l7-testing` queda LEVANTADO para inspección; teardown: `DOCKER_HOST=unix:///run/podman-rootful/podman.sock k3d cluster delete feat-l7-testing`. Offline intacto (9/9, 12/12, 13/13, parity 1.20.4, repo real OK).
L12: 2026-11-07 — Autorización del operador: todos los fixes + pushear + PR. (a) `fix(lane)` commiteado (`37b1302d`, firmado): `cmd_apply` tolera solo el error `CiliumGatewayClassConfig` sin CRD, waits de deploys siempre, `Programmed`-wait condicional; shellcheck limpio. (b) Merge: el remoto ya traía `dfe8a3b3` (merge de main post-LANE-C, autoría humana, firmado) como ancestro — no hubo que rebasear (rama pusheada = merge-only, regla 4); luego merge de `forgejo/main@8fcc9a86` (#306) limpio y firmado. (c) Sanity post-merge verde: 9/9, 12/12, 13/13, parity 1.20.4, repo real `OK new=0 missing=0 changed=0 duplicate=0 allowed=1`; firmas todas `G`; `docs/adr` intacto; base-integrity PASS (0 behind, 17 ahead). (d) Push `dfe8a3b3..fe185909` OK. PR #309 YA EXISTÍA para esta rama (no se duplicó; el push actualizó su head.sha). Pendientes humanos: socket rootful para validar el fix en cluster + `mechanism` (cluster anterior destruido por el operador); unlock OpenBao para operar `gt` sobre #309.
