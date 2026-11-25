Lane `fix/fqdn-blackhole-probe` — FQDN egress blackhole vs sintaxis CNP, más watchdog `.244/.245` en paralelo.

Scope: diagnóstico read-only del plano FQDN (`received=0`, cache vacía) y fix del watchdog que espera HTTP 200 de VIPs TS2021. Nada de datapath Cilium en vivo sin ceremonia.

## Specs

S1: "Entendido que Celium usando Envoy o sea una caché structure de Envoy Usaba FQDNS Con respecto a las rules de CnP CRD Files para llenar esa caché entonces quizás esto es simplemente una missing de sintasis y bloques en las CNP Resources a lo largo del clúster o en realidad ya existe ese code y no se está llenando el caché de fqdn s por alguna otra razón"
S2: "hagamos todo el testing necesario ya que este web tree es específicamente para eso"
S3: "redactar el link corregido y empecemos a hacer todo el deep analysis para este fqdress black hole issue"
S4: "si ya tenés la información suficiente para tirar el fix de watch dog en paralelo con un subagente hacelo vos investigas el igress black hole mientras el subagente arregla el watchdog. te parece?"

## Tasks

- T1 lane + task doc commit #1 — cubre S3 — route: parent inline — commit: pendiente
- T2 deep analysis FQDN blackhole (received/cache/rules.dns/hand-off) — cubre S1+S2 — route: parent read-only + live reads (get/describe/logs, cilium-dbg fqdn/metrics; netshoot solo con autorización) — commit: pendiente
- T3 watchdog `.244/.245` no debe esperar HTTP 200 (TS2021/TCP) — cubre S4 — route: subagent `gentle-ai-worker`, surfaces: `infrastructure/controllers/core/networking/cilium/base/arp-watchdog.sh`, `infrastructure/controllers/core/networking/cilium/base/arp-watchdog-cronjob.yaml`, `tests/` mirror si existe — commit: pendiente

## Log

- L1 (2026-11-25, pedido verbatim): "Entendido que Celium usando Envoy o sea una caché structure de Envoy Usaba FQDNS Con respecto a las rules de CnP CRD Files para llenar esa caché entonces quizás esto es simplemente una missing de sintasis y bloques en las CNP Resources a lo largo del clúster o en realidad ya existe ese code y no se está llenando el caché de fqdn s por alguna otra razón hagamos todo el testing necesario ya que este web tree es específicamente para eso así que redactar el link corregido y empecemos a hacer todo el deep analysis para este fqdress black hole issue y si ya tenés la información suficiente para tirar el fix de watch dog en paralelo con un subagente hacelo vos investigas el igress black hole mientras el subagente arregla el watchdog. te parece?"
- L2 decisiones de autorización (2026-11-25): humano autorizó abrir `fix/fqdn-blackhole-probe` off `forgejo/main` + subagente watchdog en paralelo con surfaces acotadas, sin live mutations.
