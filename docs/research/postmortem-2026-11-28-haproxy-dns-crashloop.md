# Postmortem — apagón de DNS matinal + CrashLoop de `headscale-haproxy` (2026-11-28)

**Estado:** cerrado. Arreglado. Fix PR #1099 (`c2b5aa29`, merge `9e55105b8`
18:00 -0300, rama `fix/haproxy-dns-restart`): `resolvers kubedns` +
`init-addr last,libc,none` en `apps/headscale/base/haproxy/configmap.yaml`.
Post-merge verificado en vivo: ReplicaSet nuevo `5bf9784784` con 2 pods
`RS=0`, `Loading success` sin `ALERT`, `stats;csv` dice
`headscale_plain/headscale UP` con check `L4OK`.
**Severidad:** degradación del plano de control, no outage de datos. El TLS
front de la tailnet (`vpn.athanor.fyi` → `headscale:8080`) flapeó con cada
miss de DNS; el resto del cluster siguió sirviendo una vez pasado el bache.
**Regla reusable (una idea):** [TIL haproxy-dns-startup](../til/2026-11-28-haproxy-dns-startup.md).

## 1. Resumen para el que tiene 60 segundos

A las ~09:05 -0300 ambos pods de `headscale-haproxy` entraron en CrashLoop
(32–33 restarts acumulados): `could not resolve address 'headscale'` →
`Failed to initialize server(s) addr.` → exit 1. El mismo bache de DNS
(~09:00–09:10) tumbó en cadena a `longhorn-manager` (fatal tras 2m sin el
admission webhook), al issuer nginx de authelia (`host not found in upstream`),
a `cloudflared` (SRV externo irresoluble) y dejó a miniflux/ente sin su
Postgres a las 09:30. CoreDNS corre con **1 réplica** y su pod se había
recreado a las 08:58; con un solo servidor, cualquier ventana no-Ready es un
apagón total de DNS. El fix no toca DNS: hace que HAProxy degrade a server
DOWN + reintento en vez de suicidarse. La fragilidad sistémica (1 réplica,
sin retry de arranque en varios workloads) queda como propuesta, no como
cambio.

## 2. Impacto

| Plano | Estado durante el incidente |
|---|---|
| `vpn.athanor.fyi` (TLS front headscale) | **Flapeando** — workers muriendo en cada miss de DNS |
| `longhorn-manager` | CrashLoop con `fatal: admission webhook ... not accessible after 2m0s` |
| `authelia-in-cluster-issuer` (nginx helper) | CrashLoop, `host not found in upstream` (misma clase de bug que HAProxy) |
| `cloudflared` (portfolio-site) | Shutdown por SRV externo irresoluble |
| miniflux / ente | Crash a las ~09:30 por `connection refused` a sus Postgres (plano DB todavía recuperándose) |
| Resto del cluster | Sano tras el bache; todos los pods citados volvieron solos salvo el fix de HAProxy |

## 3. Línea de tiempo (hora local -0300)

| Cuándo | Qué | Evidencia |
|---|---|---|
| ~08:58 | Pod de CoreDNS recreado (`coredns-54d4cb4b4d-ts4rz`, 1 réplica) | `kubectl -n kube-system get pods -l k8s-app=kube-dns` → `AGE 2026-11-28T11:58:27Z` |
| ~09:00 | `headscale-sample-0` recreado (9h de edad a las 18:00); varios pods con `lastState` en la ventana 09:07–09:15 | `kubectl get pods -n headscale-system -o wide`; `lastState.terminated` de longhorn/authelia/cloudflared |
| 09:05:29→09:05:40 | Worker HAProxy arranca, no resuelve `headscale` en ~11s (timeout, no NXDOMAIN), exit 1 | `logs --previous`: `could not resolve address 'headscale'` + `Failed to initialize server(s) addr.`; `describe`: `Last State: Terminated, Reason: Error, Exit Code: 1` |
| 09:07:56→09:08:25 | `longhorn-manager` loguea `read: connection refused` contra `10.43.0.10:53` cada ~2s y muere con fatal tras 2m | `logs --previous` (`webhook.go:107`, `daemon.go:230`) |
| 09:09–09:10 | `cloudflared` y el issuer nginx mueren por DNS (SRV externo / upstream irresoluble) | `logs --previous` de ambos |
| 09:10:42/52 | HAProxy reintenta con DNS ya sano: `Loading success`, backend DOWN→UP | `logs` actuales del RS viejo |
| ~09:30 | miniflux y ente crashean por `connection refused` a sus ClusterIP de Postgres | `logs --previous` (`dial tcp ...:5432: connect: connection refused`; ente hace `panic`) |
| 18:00 | Merge PR #1099 a `forgejo/main` (`9e55105b8`) | `git log forgejo/main`, `pr view 1099 --json state,merged,merged_at` |
| 18:01 | Flux reconcilia: RS `5bf9784784`, 2 pods `RS=0`, config con `resolvers` montada, backend `UP/L4OK` | `get pods`, `exec grep resolvers`, `stats;csv` |

## 4. Mediciones (comando + salida, resumida)

- `kubectl -n headscale-system get pods -l app.kubernetes.io/name=haproxy` (pre-fix) → ambos `RS 32/33`, `LAST Error/1`, edad 2026-11-23.
- `logs <pod> -c haproxy --previous --tail=200` → `[ALERT] 'server headscale_plain/headscale' : could not resolve address 'headscale'` + `Failed to initialize server(s) addr.` + `Failed to load worker (8) exited with code 1`.
- `kubectl -n kube-system get deploy coredns` → `replicas=1 ready=1`; un solo pod con el selector.
- `cat /etc/resolv.conf` (exec en el pod) → `nameserver 10.43.0.10`; `get svc kube-dns` → `clusterIP=10.43.0.10`.
- Validación del fix: `haproxy:3.1-alpine haproxy -c -V` → `Configuration file is valid`, exit 0; con backend irresoluble degrada a `disabling server`.
- Gates del PR: `validate-kustomize.sh` PASS 295|FAIL 0; `validate-kubeconform.sh` 2561 válidos, 0 inválidos; `testing:workload` PASS 14/14.
- `testing:contract` FAIL en P1 (`check-scrape-labels.sh`): solo `portfolio-site-scrape` sin allowlist + probes pre-lane — deuda preexistente, cero entradas de headscale/haproxy.

## 5. Hipótesis ordenadas (veredicto con evidencia)

- (a) **El backend headscale estaba caído — REFUTADA.** El Service es ClusterIP (`10.43.169.9`); el DNS de un ClusterIP resuelve aunque no haya endpoints. El error fue `could not resolve`, no `connection refused`.
- (b) **Ventana sin DNS por CoreDNS 1 réplica en recreación — SOSTENIDA como causa del bache.** Un solo pod recreado 08:58; entre 09:05 y 09:10 cinco workloads distintos fallan todos por DNS (`connection refused` a `10.43.0.10:53`, timeouts de ~11s). Ninguno falla por otra razón en esa ventana.
- (c) **El trigger exacto de la recreación 08:58 (rollout Flux, eviction, reboot) — NO PROBADO.** Los eventos del cluster ya rotaron (GC ~1h). Declarado unknown abajo; no bloquea el fix porque el fix es agnóstico al trigger.
- (d) **Presión/OOM del nodo — REFUTADA para este incidente.** Todos los `lastState` son `Error` con exit 1/2, ninguno `OOMKilled`; el nodo siguió `Ready`.

## 6. Barrido del resto del clúster (misma sesión, solo lectura)

| Pod | RS | Clase | Veredicto |
|---|---|---|---|
| `longhorn-csi-plugin-lb2sj` 171, `engine-image-…` 93, `csi-attacher` 68, `csi-provisioner` 69, `csi-resizer` 70, `csi-snapshotter` 33, `longhorn-manager` 82 | altos | mixta (fatal ante dependencia no-lista + churn histórico) | **Seguimiento propuesto, no tocado:** el manager de hoy murió por la misma ventana DNS; los CSI altos son deuda histórica aparte |
| `authelia-in-cluster-issuer` 50 | alta | **misma clase que HAProxy**: nginx `host not found in upstream` al arrancar | **Candidato a fix hermano** (directiva `resolver` + variable en `proxy_pass`, o retry); no tocado en este incidente |
| miniflux 16, ente 15 | media | arranque sin retry contra Postgres (`connection refused`/`panic`) | Misma familia "morir al arrancar en vez de esperar"; fix en cada app o init-wait; no tocado |
| `cloudflared` 21 | media | DNS externo durante el bache | Víctima del bache, sin bug propio evidente |
| RS≈9 uniforme (flux-controllers, cert-manager, hubble, metrics, cainjector…) | baseline | reinicios acumulados de nodo/k3s, no bugs por app | Ruido de fondo; no accionar por app |
| `node-exporter` 15, `ente`/`ntfy`/etc. | — | dentro del ruido + bache | Sin acción |

## 7. Acciones

**Hechas:** PR #1099 (resolvers + init-addr), validado con `haproxy -c`, kustomize, kubeconform, workload PASS; rollout verificado por efecto (RS=0, `Loading success`, backend UP/L4OK). TIL hermano + este postmortem + saves Engram.
**Propuestas (no hechas, dueñas del operador):** (1) CoreDNS a 2 réplicas + PDB (ojo: single-node, el valor es cubrir rollouts, no caídas de nodo); (2) fix hermano para el issuer nginx de authelia; (3) retry/wait de DB en arranque de miniflux/ente o documentar como conocido; (4) alerta de restarts/CrashLoop (hay watcher con ntfy como molde); (5) chequear la familia "morir al arrancar" en `pre-deployment-audit`.

## 8. Observability gap

Nadie se enteró por monitoreo: no hay alerta de `restartCount` ni de CrashLoop, y el apagón de DNS (el verdadero evento) no tiene ningún firing — se reconstruyó a posteriori cruzando `logs --previous` de cinco namespaces. CoreDNS con 1 réplica es un SPOF silencioso: nada lo marca como tal en ningún dashboard. El `testing:contract` rojo en P1 es anterior e independiente, pero confirma que el gate estático no cubre runtime.

## 9. Unknowns declarados

- Qué recreó el pod de CoreDNS a las 08:58 (rollout, eviction, reinicio de k3s/nodo). Los eventos rotaron; no se afirma causa.
- Si hubo más ventanas DNS entre el 23 y el 28 (los 32 restarts exceden el baseline ~9 de reinicios de nodo, pero el reparto exacto no se reconstruyó).
- Cuánto tardó cada workload citado en volver solo (todos estaban sanos a las 18:00 salvo HAProxy pre-fix).

## 10. No hecho a propósito

- No se tocó CoreDNS (réplicas/PDB), ni el issuer nginx, ni miniflux/ente: mismo incidente, decisiones separadas, cada una con su PR.
- No se montó `odd/tasks/`: fix de path chico (1 archivo), resume test OK desde el diff.
- No se leyó ningún Secret ni `.data`: solo nombres/metadata (`svc kube-dns`, `resolv.conf`, `stats;csv`).
