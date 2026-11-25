Lane `fix/fqdn-blackhole-probe` — FQDN egress blackhole vs sintaxis CNP, más watchdog `.244/.245` en paralelo.

Scope: diagnóstico read-only del plano FQDN (`received=0`, cache vacía) y fix del watchdog que espera HTTP 200 de VIPs TS2021. Nada de datapath Cilium en vivo sin ceremonia.

## Specs

S1: "Entendido que Celium usando Envoy o sea una caché structure de Envoy Usaba FQDNS Con respecto a las rules de CnP CRD Files para llenar esa caché entonces quizás esto es simplemente una missing de sintasis y bloques en las CNP Resources a lo largo del clúster o en realidad ya existe ese code y no se está llenando el caché de fqdn s por alguna otra razón"
S2: "hagamos todo el testing necesario ya que este web tree es específicamente para eso"
S3: "redactar el link corregido y empecemos a hacer todo el deep analysis para este fqdress black hole issue"
S4: "si ya tenés la información suficiente para tirar el fix de watch dog en paralelo con un subagente hacelo vos investigas el igress black hole mientras el subagente arregla el watchdog. te parece?"

## Tasks

- T1 lane + task doc commit #1 — cubre S3 — route: parent inline — commit: 88fa6afa
- T2 deep analysis FQDN blackhole (received/cache/rules.dns/hand-off) — cubre S1+S2 — route: parent read-only + live reads (get/describe/logs, cilium-dbg fqdn/metrics; netshoot solo con autorización) — commit: pendiente
- T3a watchdog script: TCP open = green para puertos TS2021, separar probe L4 de L7 opcional — cubre S4 — route: subagent `gentle-ai-worker` (task mww79bor-2-ndme, done, verificado por parent) — commit: 707b30275
- T3b watchdog cronjob+tests — cubre S4 — route: subagent `gentle-ai-worker` (task mww79bou-3-zvj3, done) — commit: n/a, knobs dropeados por parent (ver L5), cronjob vuelve a HEAD

## Log

- L1 (2026-11-25, pedido verbatim): "Entendido que Celium usando Envoy o sea una caché structure de Envoy Usaba FQDNS Con respecto a las rules de CnP CRD Files para llenar esa caché entonces quizás esto es simplemente una missing de sintasis y bloques en las CNP Resources a lo largo del clúster o en realidad ya existe ese code y no se está llenando el caché de fqdn s por alguna otra razón hagamos todo el testing necesario ya que este web tree es específicamente para eso así que redactar el link corregido y empecemos a hacer todo el deep analysis para este fqdress black hole issue y si ya tenés la información suficiente para tirar el fix de watch dog en paralelo con un subagente hacelo vos investigas el igress black hole mientras el subagente arregla el watchdog. te parece?"
- L2 decisiones de autorización (2026-11-25): humano autorizó abrir `fix/fqdn-blackhole-probe` off `forgejo/main` + subagente watchdog en paralelo con surfaces acotadas, sin live mutations.
- L3 admission del writer (2026-11-25): primer intento rechazado por formato de surfaces (texto fuera del backtick, nuestro), segundo por Writer rule (falta `Spec:` + single writer). Se parte T3 en T3a/T3b disjuntos para relanzar doble writer con `Spec: odd/tasks/fqdn-blackhole-probe.md, T3a/T3b` (ver `gentle-pi` orchestrator Writer rule, no config homelab).
- L4 T3a verificado por parent (2026-11-25): `bash -n` OK; veredicto 100% TCP (`check_vip` rompe al primer handshake, `l7_note` corre post-veredicto y solo imprime INFO, `|| code="000"` no puede fallar); 400/426/000 clasificados sanos para TS2021; sin mutación live; scratch /tmp del worker eliminado. Commit 707b30275.
- L5 T3b cerrado con drop (2026-11-25, decisión parent, reversible): el cronjob declaraba `TCP_ONLY_TARGETS`/`HTTP_PROBE_PORTS` que el script T3a no lee (veredicto L4-only para todo puerto) — config muerta que implica comportamiento inexistente, y el rationale TS2021 ya vive en el header del script. Doctrina del repo: stale doctrine is not evidence. Si el humano prefiere policy-of-record, veto en review y se restaura. Bonus del worker: header decía exit 2 para VIP sin puertos pero el código devuelve 1 — arreglado el doc (sin cambio de comportamiento; cambiar el código alteraría alerting y eso sí es del humano). Validadores re-corridos tras el drop.
