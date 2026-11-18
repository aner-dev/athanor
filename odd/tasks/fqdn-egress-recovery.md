# fqdn-egress-recovery — resolver el hop ToFQDNs caído (L2 host + ADR estándar L7)

ToFQDNs está roto en el cluster: sin `rules.dns` no hay redirect al proxy
(L1 probado); con redirect, el proxy no resuelve (L2 abierto, EAI_AGAIN).
Este feature lleva el L2 en sesión fresca con command chains exactas y draftea
la ADR del estándar L7-DNS. Nada se mergea hasta que un canario pruebe
resolución punta a punta (un merge hoy rompería hasta el DNS).

Status: Active. Date: 2026-11-13 (last Status change).

Branch TBD (la crea el humano; el fix `fix/cilium-fqdn-dns-rule` ya existe y está pusheado, sin PR) from `forgejo/main` `35a4552e`. Delivery: `ask-on-risk`. Test runner: `none (live verification by effect: fqdn cache rows + ddns Completed + monitor proxy verdict)`.
Lane: `live` (el redirect/tproxy es estado BPF+kernel del nodo único; k3d no lo reproduce; el guest KVM de `docs/research/kvm-repro-lane-design.md` queda como alternativa si el host se declara no-tocable).

## Problem

Veredicto vigente: config nuestra en L1 (CNPs sin `rules.dns`), plataforma abierta en L2 (proxy mudo con redirect instalado). Canario 1 (matchName): sin cambio (113, caché 0). Canario 2 (matchPattern `*` exacto del doc): redirect SÍ instala pero DNS muere (EAI_AGAIN, 3.5 min de reintentos). Live verificado limpio, sin drift. Upstream review delegado en fondo (subagent `mwey959z-1-jhph`); plegar su veredicto al sintetizar T3.

## Specs

- **S1** Sesión fresca, no esta: "quiero hacerlo en sesion fresca, no aca, asi que dame las command chains y crea el oDD". Check: el trabajo host se ejecuta en sesión nueva con el humano presente; esta sesión solo deja el doc, las chains y el mirror.
- **S2** Acciones host con chains exactas: "que acciones tenemos que haaacer para el host privilegiado ?" Check: cada chain nombra comando + args exactos, con rollback garantizado; `doas` solo líneas angostas pre-aprobadas por comando, nunca blanket.
- **S3** ADR del estándar L7: "deberiamos draftear una ADR para un 'rules.http' como estandar?" Check: ADR drafteada con skill `adr-author` leído primero; alcance recomendado DNS-only (`rules.dns` + `toFQDNs`, probado) con `rules.http` explícitamente fuera (otro envelope de costo: Envoy L7 por workload, evaluación propia).
- **S4** "testeá!" antes de cualquier PR: "la root cause seria DNS cache vacio? y estas diciendo que lo arreglaste?" Check: la caché vacía es síntoma, no causa; ningún canario dio verde todavía; la rama `fix/cilium-fqdn-dns-rule` NO se convierte en PR hasta que un canario muestre filas en caché + `Completed` (mergear hoy = regresión de DNS).
- **S5** Resolver el hop: "resolver este hop fallido, literalmetne no podemos usar toFQDNs!" Check: ToFQDNs punta a punta funcionando (lookup aprende IP → SYN permitido) o decisión explícita de workaround (`toCIDRSet`) / upstream con bundle L1+L2.

## Tasks

- T1 [ ] S1, S2 — Recon host read-only (chain A): reglas TPROXY en mangle/nat, `xt_TPROXY` cargado o no, sysctls `src_valid_mark`/`accept_local`. Route: fresh-session inline (humano presente por si `doas` pide pop-up).
- T2 [ ] S2, S4 — Trial B0 primero (favorito upstream): `sysctl -w net.ipv4.conf.lxc*.accept_local=1` (medido: all.src_valid_mark=1, lxc accept_local=0; familia #48706/#46260 con EAI_AGAIN idéntico, fixeado con accept_local solo en k3s single-node) + canario ddns + medir 3 min; rollback `=0`. Si B0 no mueve nada, trial B (modprobe). Route: fresh-session inline, auth por comando.
- T3 [ ] S4, S5 — Decisión de fix-path con evidencia T1–T2: (a) merge rules.dns si el canario da verde; (b) reescribir issue upstream con L1+L2 si el proxy sigue mudo; (c) `toCIDRSet` acotado solo si el humano lo ordena. Route: fresh-session inline (decision, no code). Background upstream review se pliega aquí.
- T-rules-dns [x] S5 — Re-aplicar `rules.dns` sobre el layout de dos lanes (branch `fix/dns-proxy-engage`, base `3dfd1c2a`, 2026-11-15): authored en `ccnp-coredns.yaml` (ambas lanes `:53` del `ccnp-global-dns-egress`). Live acceptance sigue pendiente y corre en orden — criterios y rollback en la sección fechada de abajo. Reabre T3(a) sobre el layout vigente (L6 midió ese canario contra un CNP de workload de una sola lane).
- T4 [ ] S3 — Draft ADR estándar L7-DNS (leer skill `adr-author` + ADR-053/055 primero; scope DNS-only por defecto). Route: fresh-session inline (nueva rama `docs/` del humano).
- T5 [ ] S1–S5 — Closeout: verificar verde (caché + ddns + monitor), mirror al día, reportar, `wt remove` de worktrees mergeados (retiro humano). Route: fresh-session inline.

## Command chains (sesión fresca; nada de esto corre aquí)

Chain A — recon read-only (segura, un pop-up `doas` como máximo):
```
doas iptables -t mangle -L -n -v 2>&1 | grep -iE 'tproxy|dport 53|dns'
doas iptables -t nat -L -n -v 2>&1 | grep -iE 'tproxy|dport 53|dns'
lsmod | grep -iE 'tproxy|xt_socket'
sysctl net.ipv4.conf.all.src_valid_mark net.ipv4.conf.default.accept_local
```
Éxito: ver reglas con target TPROXY hacia el proxy o confirmar su ausencia (ese dato decide T2).

Chain B0 — sysctl accept_local (favorito, reversible, sin módulos):
doas sysctl -w net.ipv4.conf.lxc*.accept_local=1 && sysctl net.ipv4.conf.lxc01 2>/dev/null | head -n 2
# (si el glob no expande en doas, uno por uno con el nombre exacto de `ls /proc/sys/net/ipv4/conf/`)
# luego canario ddns idéntico al de Chain B (patch rules.dns + job manual + medir caché/logs 3-4 min + cleanup)
# rollback al cerrar (sí o sí): doas sysctl -w net.ipv4.conf.lxc*.accept_local=0
# Por qué primero: upstream #48706 (OPEN, 1.20.1-1.20.x) + comentario en #46260
# (k3s single-node, transparent DNS, EAI_AGAIN → 200 solo con accept_local=1).
# Nuestro EAI_AGAIN post-redirect calza exacto con esa firma.

Chain B — trial reversible (auth por comando, humano mirando):
```
doas modprobe xt_TPROXY && lsmod | grep xt_TPROXY
kubectl -n ddns-updater patch cnp ddns-updater-cnp --type=json -p='[{"op":"add","path":"/spec/egress/0/toPorts/0/rules","value":{"dns":[{"matchPattern":"*"}]}}]'
kubectl -n ddns-updater create job ddns-manual-T2 --from=cronjob/ddns-updater
# medir 3-4 min: cilium fqdn cache list | grep -E 'api.ipify.org|desec.io' + logs del pod (EAI_AGAIN vs 113) + monitor verdict
kubectl -n ddns-updater delete job ddns-manual-T2
kubectl -n ddns-updater patch cnp ddns-updater-cnp --type=json -p='[{"op":"remove","path":"/spec/egress/0/toPorts/0/rules"}]'
doas modprobe -r xt_TPROXY
```
Reglas de seguridad: flux es dueño de la CNP (revierte drift solo en ~1 min; si revierte a mitad del canario, re-aplicar y reintentar, nunca tocar flux); borrar siempre el job manual; backup previo con `get -o yaml` si se edita a mano.

Chain C — solo si A/B no concluyen (diseñar en fresca): trazar el dial upstream del proxy / sysdump con proxy-debug; placeholder, no ejecutar a ciegas.

## Log

- L1 (user, verbatim, 2026-11-13): "pero entonces, deberiamos draftear una ADR para un 'rules.http' como estandar? 2: que acciones tenemos que haaacer para el host privilegiado ? quiero hacerlo en sesion fresca, no aca, asi que dame las command chains y crea el oDD"
- L2 (decision, 2026-11-13): Alcance ADR recomendado DNS-only (probado por canarios); `rules.http` fuera por ahora (otro envelope). Racionalización pedida en el turno anterior quedó respondida ahí.
- L3 (evidence, 2026-11-12/13): Canario 1 matchName = sin cambio (113, caché 0). Canario 2 matchPattern `*` = redirect instala pero DNS muere (EAI_AGAIN, 3.5 min reintentos por restartPolicy). Live limpio verificado (0 rules), jobs manuales borrados. Rama `fix/cilium-fqdn-dns-rule` pusheada, PR detenido (merge = regresión de DNS hoy).
- L4 (open, 2026-11-13): Subagent upstream `mwey959z-1-jhph` en fondo; plegar a T3. KVM guest (`docs/research/kvm-repro-lane-design.md`, `/dev/kvm` presente, `qemu` ausente) como alternativa si el host se declara no-tocable.
- L5 (decision, 2026-11-13): Review upstream volvió COMPLETO y se plegó: familia #48706/#46260/#47591/#46284 (src_valid_mark=1 ∧ accept_local=0, EAI_AGAIN idéntico al canario 2, fix accept_local solo) pasa a primer intento (Chain B0 + T2); Q1 confirmada con cita del doc (L7 DNS requerida); Q2 confirma standalone proxy NO ayuda (comparte redirect); #44064/#30744/#31197 descartados por precondiciones ausentes acá. Novedad: combo exacto no reportado → upstream issue viable solo con bundle L1+L2 completo.
- L6 (evidence+decision, 2026-11-13, live session con humano presente): B NEGATIVO 13:33–13:37 (modprobe xt_TPROXY + matchPattern `*`: caché vacía, EAI_AGAIN, job Failed) con rollback verificado; B0 NEGATIVO 13:56–13:58 (accept_local=1 en 69 lxc* + mismo canario: caché vacía, mismo EAI_AGAIN, job Failed; monitor 60s = 100 líneas de ruido datapath normal sin drop ni proxy verdict para el pod; agent-log window = solo queue-full self-noise del propio monitor) con rollback a 0 verificado. Flux NO revirtió el patch en ninguna ventana de 3.5 min (canario estable sin tocar flux). Job manual borrado y CNP limpia verificada en ambos; host revertido y verificado (módulo fuera, 69 lxc*=0). Issue upstream drafteado en /tmp/cilium-fqdn-upstream-draft.md pero PARKED por boundary filosófico del operador (Cilium no lee issues IA; el operador no postea manual). Decisión T3: (a) descartado, (b) en pausa, (c) solo con orden explícita. TILs: standalone-ROI-negativo + accept_local-B0-refutado. Next: T4 ADR.
- L7 (evidence, 2026-11-13): T4 cerrado de punta a punta en lane docs/adr-dns-egress-standard (base forgejo/main 1f366a7d; NNN 120/121 ocupados por #437 → ADR-122 Proposed DNS-only). Commit 25b16b96 firmado G + Signed-off-by, push forgejo, PR #441 open (label type:docs, assignee forgejo_admin, mergeable yes, 13 checks pending; base-integrity + check-adr PASS pre-commit). Merge + wt remove quedan humanos tras fresh-session review.
- L8 (evidence, 2026-11-13): Post-merge #441 GREEN. Tip forgejo/main 78c6f222 = merge #441; ADR-122 + INDEX row verificados en main; PR state merged (author forgejo_admin, 0 comments); check-adr 7/7 + base-integrity PASS en throwaway de 78c6f222 (removido). Retiro 2026-11-13 hecho por el agente bajo orden explícita: rama remota borrada en servidor (auto-delete) + ref stale podado, rama local y worktree removidos por wt remove (dir fuera), marker nunca existió (get vacío, clear no-op). Base movió: #438 y #439 (feat/fqdn-observability: VMRule + dashboard + canario CronJob) también mergeados; el canario observability ahora corre en cluster y es la próxima fuente de señal.

## Rules.dns re-applied on the two-lane layout (2026-11-15)

Lane: `fix/dns-proxy-engage` (repo-only; the live cluster is not touched from this
worktree). One file changes:
`infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml`.

### Defect

The DNS proxy of the cilium-agent never sees pod DNS traffic, so `toFQDNs`
selectors are loaded but never populated and every `toFQDNs` egress is denied.
Cilium installs the proxy redirect only for a `:53` egress entry that carries
`toPorts[].rules.dns`. `ccnp-global-dns-egress` has two `:53` allow entries — the
ADDRESS lane (`toCIDRSet: 10.43.0.0/16`, for the datapath variant where the
ClusterIP is not translated before the policy check) and the IDENTITY lane
(`toEndpoints` kube-dns, the post-DNAT form that matches in production) — and
neither carried the rule. An allow without `rules.dns` interposes no proxy, so the
cache stays empty and the identity never materializes.

### Evidence chain

- `cilium_policy_l7_total{proxy_type="fqdn"}` = `received=0`, `forwarded=0`,
  `denied=0`, `parse_errors=0` — agent metrics, live cluster: the proxy has never
  seen a query.
- `cilium_fqdn_selectors=34` and
  `cilium_identity_label_sources{source="fqdn"}=34` — agent metrics: 34 selectors
  and 34 FQDN identities are loaded and waiting.
- `cilium_feature_network_policies_fqdn_policies_total{action="add"}=12` — agent
  metrics: 12 policies carrying `toFQDNs` were accepted. Counts policy adds, not
  proxy traffic, so it is green in a fully broken cluster.
- `cilium-dbg fqdn cache list` → empty — CLI on the agent: nothing was learned.
- `cilium-dbg monitor --type trace --related-to <lidarr endpoint>` during
  `getent hosts api.lidarr.audio` inside the pod → no `-> proxy port` decoration
  for `:53`; the response arrives from `10.42.80.71:53`, the CoreDNS **pod IP**,
  i.e. the kube-dns ClusterIP is DNAT'd before any L7 hook.
- Workload symptom: `curl https://api.lidarr.audio` and
  `https://indexers.prowlarr.com` return `000` while DNS resolves fine; with
  `policyDenyResponse=icmp` the denial surfaces as an instant `EHOSTUNREACH`,
  which reads like "no route" rather than a policy miss.

### Decision

Add `rules: {dns: [{matchPattern: "*"}]}` to the `toPorts` entry of **both**
lanes, keeping the existing ports. The redirect has to be attached to whichever
entry matches, and the two entries exist precisely because two datapath variants
exist; attached to one lane only it is silently absent on the other.

### Why the stale branch was not merged, and what was carried from it

Commit `4c3127b9` ("fix(cilium): engage DNS proxy on global DNS egress for
toFQDNs learning") on branch `fix/cilium-fqdn-dns-rule` is **279 commits behind**
`forgejo/main` and its version of this policy predates the two-lane layout, so it
is structurally superseded: merging it would either conflict or re-introduce the
single-lane file. What was carried forward is the intent and the reasoning — the
`rules.dns` entry, `matchPattern: "*"`, and the observation that `:53` to the
resolver was already allowed so the pattern widens no permission — re-expressed
on the current layout, with the provenance recorded in the file itself.

### Acceptance criteria (in this order)

1. `cilium_policy_l7_total{proxy_type="fqdn",rule="received"} > 0` — the proxy is
   in the path at all.
2. `forwarded > 0` **and** `cilium-dbg fqdn cache list` non-empty — answers are
   being observed and learned, not just received.
3. Lidarr and Prowlarr `curl https://api.lidarr.audio` / `https://indexers.prowlarr.com`
   go `000` → `200` — the end-to-end effect.
4. Differential `cilium-dbg monitor --type trace --related-to <ep>` trace during a
   pod `getent`: `-> proxy port` present on the `:53` flow (absent before this
   change).

### Risk

- The DNS proxy is now engaged cluster-wide for every pod: one more component in
  the DNS path, added latency per query, cache memory per endpoint, and a new way
  for DNS to fail (the previously measured `rules.dns` canary installed the
  redirect and still returned EAI_AGAIN — see L3/L6 — so criterion 1 is not
  sufficient on its own and DNS must survive while criteria 1–4 are measured).
- `matchPattern: "*"` widens **no** permission: `:53` to the resolver was already
  allowed by this policy, and per-name gating stays in each workload's own
  `toFQDNs` selectors.

### Rollback

Remove the two `rules` blocks: delete the `rules:` key under each `toPorts` list
item of `ccnp-global-dns-egress` (or `git revert` the commit if it is already
merged). The redirect disappears with them and the cluster returns to today's
behavior — degraded for `toFQDNs`, no outage anywhere else.

## INCIDENT 2026-11-15: rules.dns engaged the proxy and took pod DNS down

`#510` merged and applied: the two `:53` lanes went out with `rules.dns` and Flux
applied them. Result within a minute: **pod DNS broke cluster-wide** —
`getent hosts` returned rc=2 in `victoriametrics`, `kube-system` and `default` —
while the host kept resolving. The FQDN proxy counted `received=0` throughout,
so the redirect was installed and the queries were delivered nowhere: the same
pod -> L7 proxy hand-off defect measured for the gateway VIP
(`odd/tasks/pod-gateway-vip.md` L11-L12, Envoy listener without
`IP_TRANSPARENT`). Before this change DNS worked precisely because it was
*not* proxied.

Mitigation: the CCNP was re-applied from the pre-`#510` revision (`059f83f5^`)
on the live cluster; DNS recovered immediately (verified in two namespaces).
This revert makes that durable in git.

Consequence for the plan: **B cannot land before A.** Engaging a proxy whose
hand-off is broken converts "toFQDNs silently deny" into "DNS dies". The order
is therefore A (fix the hand-off) → then re-attempt B with the acceptance
criteria starting at `received > 0`.

What is kept from `#510`: the TIL, the acceptance-criteria ordering and the
retro-correction of L5 — all still correct. What is withdrawn: the policy
change, until the hand-off works.

## Estado final del incidente (2026-11-15, tarde)

Lo que se estabilizó y lo que quedó abierto, medido al cierre:

- **Cilium**: defaults del chart (`#517`, `c464e97e`). Dos experimentos retirados
  (socket-LB, BPF TPROXY), un tercero nunca aplicado (`rules.dns` ya revertido en
  `#514`). El ConfigMap vivo no lleva ninguna clave propia.
- **DNS**: sano en `victoriametrics`, `flux-system` y `kube-system`
  (`getent hosts quay.io` → OK desde un pod de cada uno).
- **Ingress**: `forgejo` 200, `authelia` 200, `grafana` 200.
- **Forgejo**: recuperado **desde git** con `#518` (bloque `gitea.oauth`
  retirado). El HR quedó `Ready=True` con el `oauth` **ausente en el spec**, pod
  1/1. El bloque no vuelve hasta que exista un login completo (los cuatro
  chequeos de `odd/tasks/forgejo-oidc-discovery.md`).
- **`toFQDNs`**: tan roto como antes de la sesión. `received = 0` sigue siendo el
  síntoma del hand-off, no de la política.
- **Guard nuevo**: `tests/scripts/test-ccnp-dns-l7-absent.sh` como GATE en
  `pr-gate.yaml` (`#522`) — el plano DNS no puede volver a llevar L7 ni selectores
  FQDN sin que el gate lo nombre. RED contra `38f480cb^`, GREEN contra `main`.

### Lecciones de método (costaron caídas, no líneas)

1. **Un valor de chart no está probado hasta verlo en el ConfigMap renderizado y
   en el efecto medido**, y con el agente reiniciado. Los gates de schema no ven
   ninguna de las dos cosas.
2. **Enganchar un proxy con el hand-off roto no "no arregla": rompe lo que
   funcionaba.** Orden A → B, con `received > 0` como primera condición de B.
3. **Un `probe` se lee con status y tiempo, nunca por exit code.** Tres veces un
   `wget`/`python` sin captura convirtió una falla en "timeout" y produjo dos
   afirmaciones falsas.
4. **DNS roto ⇒ Flux no fetchea ⇒ re-aplica el artefacto viejo** (que contiene la
   política rota). El corte es suspender la capa, arreglar el objeto vivo, esperar
   que el **source** avance, reanudar.
5. **Con Forgejo caído no se puede pushear el fix** (su frontend SSH queda sin
   backend) **ni Flux puede clonar**: el círculo se rompe parcheando el HR vivo
   primero.
