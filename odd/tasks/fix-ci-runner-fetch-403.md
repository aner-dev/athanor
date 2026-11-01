# Lane fix/ci-runner-fetch-403 — CI parado: runner 403 en FetchTask

Estado: RECUPERADO 2026-10-30 ~22:32 UTC (run 445 Running). Fix inmediato: rollout restart
del runner (conexión gRPC vieja con identidad Cilium muerta). Propuesto duradero: FQDN
forgejo.athanor.local en la CNP (commit separable, sin push/PR sin orden).

## S1 — Síntoma (re-verificado al arrancar, 22:18–22:19 UTC)

- `forgejo-runner-555565b7c8-vhgjb` (ns forgejo-runner): Running, log repite cada 2s
  `failed to fetch task error="permission_denied: 403 Forbidden"`.
- Primer 403: `2026-10-30T21:58:49Z`. Último FetchTask 200 en Forgejo: `21:58:47Z`. Corte limpio en 2s.
- Runs 443/445 en espera ("Waiting for a label debian-slim"); 441/442 Failure (fallo propio
  del src-pipeline, fuera de este lane).

## S2 — Hipótesis descartadas con evidencia (ambos lados)

- (1) Token revocado/expirado en Forgejo: NO. Sin actividad admin de runners en logs Forgejo
  (ventana 20:50–22:20 UTC, sin GET/POST a /admin/actions/runners ni borrados por API).
  /secrets del pod intacto desde el arranque (mtime 11:14:31Z); ESO Ready desde 11:15:51Z
  sin resync en ventana; Secret con 9d de antigüedad.
- (2) Secret rotado/desincronizado (broker/sops): NO. Sin líneas de ESO para forgejo-runner
  en 60m; Secret no reescrito.
- (3) Restart de Forgejo con config vieja: NO. Pod forgejo-forgejo-xxx con 11h de uptime,
  sin restarts en ventana. HTTPRoute/CEC/Gateway sin cambios (sept–17-oct).
- Red/Gateway: NO. Desde el MISMO pod: `GET /api/healthz` → 200 con cuerpo; POST sin auth
  a FetchTask → 415/401 con respuesta de la app (todo logueado en Forgejo). El path llega.

## S3 — Causa raíz: conexión gRPC longeva con identidad Cilium muerta

- Hubble (live): polls del daemon (H2 POST …/FetchTask, sport 44162, conexión del arranque
  11:14) → `http-request DROPPED` en egress del pod → Envoy local 403. Nunca llegan a Forgejo
  (cero líneas FetchTask del daemon tras 21:58:47; las pruebas frescas SÍ se loguean).
- Conntrack nodo: `10.42.102.214:44162 → .241:443 SourceSecurityID=116050`.
- Endpoint 3577 tiene HOY identidad **108009**; **116050 ya no existe** (404).
- `ciliumidentity 108009` creada **2026-10-30T21:28:19Z** → el endpoint cambió de identidad
  a las 21:28 (re-etiquetado), la conexión vieja quedó con la identidad rancia.
- A las 21:58:48 el GC de identidades eliminó 116050 (30 min de gracia ≈ delay del operator)
  → fail-closed sobre identidad desconocida → 403 cada 2s.
- Conexiones nuevas (108009) pasan: el restart lo confirma.

## S4 — Fix inmediato (aplicado 22:30 UTC, sin tocar git ni secretos)

- `kubectl rollout restart deploy/forgejo-runner -n forgejo-runner`
  Pod nuevo `forgejo-runner-569f967bd9-q2l9w` (10.42.173.174): FetchTask 200 + tasks 3607+ OK.
- Cierre: **run 445 → Running 22:32 UTC** (Branch name ✓, Base integrity ✓, L2 render en curso).
  Runs 441–443 en Failure por causas propias del src-pipeline (lanes fix-ci-*), no de este lane.

## S5 — Fix duradero propuesto (commit separable, REQUIERE orden push/PR)

- La CNP `forgejo-runner-cnp` solo permite egress a forgejo-pods:3000 + FQDNs públicas:443.
  El path real del daemon (VIP internal-gateway .241:443 = world) NO está cubierto por ninguna
  regla: funcionaba por bypass de conexión establecida + suerte. Próximo flip de identidad + GC
  = misma caída.
- Propuesta: agregar `matchName: forgejo.athanor.local` (y evaluar `registry.athanor.local`)
  a `toFQDNs` :443 en `apps/forgejo-runner/base/networking/cnp.yaml`.
- Seguimiento abierto: qué re-etiquetó a las 21:28:19 (¿metrics-scrape u otra automatización?);
  si recurre, fijar causa del churn de identidades.

## Log

- L1: pedido original del lane verbatim (sesión): CI parado, runner 403, re-verificar al arrancar,
  alcance/prohibiciones, hipótesis en orden, cierre con run Running + doc + espejo.
- 22:18–22:32 UTC: investigación + restart + verificación 445 Running. Sin valores de secretos
  impresos ni pedidos en ningún momento.
- L2 (seguimiento +14h, 2026-10-31 12:21 UTC): sin recurrencia del 403 (FetchTask 200 cada 2s,
  180/6m). Churn ajeno 12:00 UTC: forgejo/db/runner recreados (h pn Longhorn CSI "driver not
  found" + ESO openbao-store not-ready transitorio, ambos recuperados: ES synced 12:03:33Z).
  Daemon sin retry en Declare (exit 1 ante 503 con Forgejo caído) → 4 restarts hasta que Forgejo
  levantó; se auto-recuperó. Runs 443/445/446 ejecutaron (failures propios del src-pipeline).
  Identidad 108009 viva 14h, sin nuevo flip. Nodo sin reboot (Ready desde 12-oct).
- L3 (2026-10-31, orden humana): pusheado doc+follow-up SIN el commit FQDN (rama
  fix/ci-runner-cnp-fqdn preserva c856ac4d para discusión aparte); implementado
  scripts/check-runner-path.sh (watcher workstation: 403-rate, stale-ID predictivo por
  `identity get` autoritativo, Declare-fail; contrato watcher-scripts.md).
