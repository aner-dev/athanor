# El gateway no es el pod de Envoy: es la entidad `ingress`

## Contexto

2026-11-12, post-merge de #397 (qui, la UI de qBittorrent). La ruta
`https://qui.athanor.local/` devolvía **503 en 5.0 segundos clavados** con el
pod 1/1 y los endpoints ready (`10.42.156.239`, `ready=true serving=true`).
Directo al pod (port-forward) respondía 200 al instante, y la ruta control
`prowlarr.athanor.local` por el mismo gateway interno respondía 302 en 8 ms.
La CNP `qui-cnp` tenía lane de ingress `fromEndpoints: {app.kubernetes.io/name:
cilium-envoy, k8s:io.kubernetes.pod.namespace: kube-system}` — copiada del
molde viejo de ntfy.

## La sorpresa

El tráfico del gateway **no llega con la identidad del pod de Envoy**: llega
con la identidad reservada `ingress` (Hubble: SYN desde identity 8).
`cilium-envoy` corre hostNetwork, no tiene identidad de endpoint, así que el
`fromEndpoints` no matchea nunca y Cilium responde POLICY_DENIED. El síntoma es
exacto y repetible: **503 con endpoints sanos + timeout de ~5s** (el connect
timeout de Envoy; el body pasa de 19 a 91 bytes cuando EDS ya conoce el host
pero el SYN muere en la policy).

El repo ya lo sabía: la CNP de grafana lo documenta
(`apps/observability/grafana/base/networking/cnp.yaml`: "cilium-envoy runs
hostNetwork (no endpoint identity), so `fromEndpoints: {cilium-envoy}` never
matches... UI 503 with ready endpoints, T6 live 2026-10-30"). La lane de qui
ignoró ese precedente y copió el molde equivocado (ntfy todavía lo usa: es un
sospechoso conocido, fuera de scope). El fix (#403) es la lane entidad:

```yaml
- fromEntities:
    - ingress
  toPorts:
    - ports:
        - port: "7476"   # puerto del CONTENEDOR, no del Service
          protocol: TCP
```

## Qué hacer la próxima vez

1. Un 503 con endpoints ready no es problema de la app: es policy. Ir directo a
   la CNP antes que al Deployment.
2. El test de control vale oro: una ruta hermana por el mismo gateway que
   responde en ms descarta el plano entero (Envoy, EDS, DNS) y deja solo la
   policy del workload.
3. El tiempo del 503 también habla: ~ms = "no hay upstream" (EDS vacío);
   ~5.0s clavados = connect timeout (hay host, el SYN muere — policy o red).
4. Ante dos moldes (ntfy `fromEndpoints` vs grafana/prowlarr `fromEntities`),
   gana el que tiene evidencia live, no el más copiado.
