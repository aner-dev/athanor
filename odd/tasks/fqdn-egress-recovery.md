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
