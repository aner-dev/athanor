Lane `pilot/fqdn-redirect-repro` — reproducir el blackhole FQDN en K3D descartable y decidir fix-path vs parked.

Scope: time-boxed, report-only. Cluster K3D efímero con el pin de Cilium de prod, CNP sintética `toFQDNs` + `rules.dns` de prueba, probe pod, y medición received/cache/hand-off. Nada del clúster vivo. `lane: k3d-disposable-scoped` (bootstrap Flux salteado a propósito: repro sintético, no validación de slice; isolation model + teardown agent-owned según skill k3d-local-dev §6).

## Specs

S1: "quizás inclusive spinear up un K3D clúster y crear un DNS rule de test y replicar o reproducir el issue de vuelta para ver si el caché se fixea o no se llena, y posterior a eso, no deberíamos crear un análisis deeply para un ODD de configuración y fixing the data path, ya que el consumidor del Redirect está roto."
S2: "K3D flow ya esta able de ser hecho, estas autorizado."
S3: "ejecutá y abrí todo"

## Tasks

- T1 lane + tracker commit #1 — cubre S3 — route: parent inline — commit: pendiente
- T2 k3d repro: Cilium prod-pin + CNP sintética rules.dns + probe; medir received/cache/hand-off — cubre S1 — route: subagent `gentle-ai-worker` (task mww8ffay-5-r1fw, done, verificado por parent) — commit: 13cf5981b
- T3 bundle upstream + veredicto (fix-path vs parked) — cubre S1 — route: parent synthesis desde evidencia T2 — commit: este (cierre)

## Veredicto T3 (2026-11-25, parent)

**`rules.dns` solo NO llena el caché** (filas 3/9: redirect programado, `received=0`, caché vacío, DNS del workload muerto) — re-agregarlo al repo repetiría #510; el GATE se queda. **Con `src_valid_mark=0` el caché SÍ se llena** (`+14/+14`, `example.com/org` + IPs, curl 200) y la vuelta a 1 lo rompe — causalidad, no orden. Root-cause class: interacción host-sysctl × redirect TPROXY (mark `0xd7920200`, `& 0xf00 = 0x200`), con sitio exacto del drop NO medido (`in_martian_src` plano — no citar fib/martian como medición). La guarda del TIL gateway no sirve en este camino (mark distinto).

**Fix-path, ninguno es manifiesto de repo**: (a) host-plane `all.src_valid_mark=0` — cambio de semántica de red del host más allá de Cilium, lo ejecuta el humano, con plan de rollback; (b) guarda mangle estrecha nueva para la familia DNS — requiere diseño+medición en K3D; (c) upstream con este bundle (`REPORT.md` §3-4 + `raw/`). **Dato que falta y es del humano**: valor de `net.ipv4.conf.all.src_valid_mark` en el nodo prod (una lectura read-only: `sysctl net.ipv4.conf.all.src_valid_mark`). Sin ese dato no se decide entre (a)/(b)/(c).
**Parked, no**: hay fix-path host-plane medible; lo que queda parked es el file upstream (constraint vigente).

## Log

- L1 (2026-11-25, pedido verbatim): "Ok, la verdad que el Watch Dog Script me parece espectacular y muy funcional. Pero inclusive podríamos extender su funcionalidad para que cubra todo el reporte y observability que está haciendo de Cilium y Cube System relacionado. Es decir, quizá extenderlo a incluso a Core DNS y demás. No quiero crear un monstruo innecesariamente y hacer over engineering. Simplemente quiero analizar si podemos explotar un poco más del juego de su potencialidad. Que actualmente está siendo implementado óptimamente." + "K3D flow ya esta able de ser hecho, estas autorizado. ejecutá y abrí todo"
- L2 autorización + scoping (2026-11-25): humano levantó `podman-rootful-k3d` y autorizó el flow K3D; teardown del cluster agent-owned según skill §6 (a/b/c) y verificado por parent (`k3d cluster list` final solo muestra `feat-supersonic-config`, ajeno e intacto). Cilium parity 1.20.4 confirmada contra `repository-oci.yaml`. Sin SOPS/flux bootstrap: el repro no tocó secretos ni ramas.
- L3 cierre (2026-11-25): T2 verificado por parent (REPORT.md §3-4 contra `raw/3,5,6,8,9`; fila 7 contaminada descartada y rehecha como 8 — T3 no la usa). Evidencia commiteada en 13cf5981b. Contaminación conocida: residuo de identidad fqdn en ipcache exige restart del agente entre filas. Follow-up abierto para el humano: leer `src_valid_mark` en prod + decidir (a)/(b)/(c).
- L4 dato faltante cerrado (2026-11-25, lectura autorizada por el humano, read-only vía `exec ds/cilium`, sin mutación): prod tiene `net.ipv4.conf.all.src_valid_mark = 1` (default de fábrica; `eth0 = 0`). **Prod está exactamente en la condición rota del lane** — el hallazgo K3D transfiere directo: `rules.dns` en prod moriría igual; el fix-path pasa por `all.src_valid_mark` (host-plane) o guarda DNS-específica. Decisión (a)/(b)/(c) lista para el humano.
