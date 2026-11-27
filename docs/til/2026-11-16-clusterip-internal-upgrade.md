# ClusterIP no es un downgrade: para tráfico in-cluster es mejor que el VIP

**Qué creíamos:** que pedirle a un pod que hable por ClusterIP en vez de
`https://app.athanor.local` era resignar algo: perdíamos "la" dirección
canónica y aceptábamos un parche hasta que Cilium arregle el hand-off
pod→VIP.

**Qué es en realidad:** para llamadas server-side desde pods, ClusterIP es
un hop menos (BPF LB directo a pod-IP, sin pasar por Envoy), sin timeout
determinista de 5-6 s y sin depender del estado del mangle/TPROXY del nodo.
El VIP existe para browsers, no como bus interno. Medido: host→VIP 200 en
~11 ms contra pod→VIP `status=000` a 6-8 s, mismo destino; pod→ClusterIP
200 en ms. El hand-off loopback (`127.0.0.1:12759`, fwmark `0xb00`,
`transparent` presente) se traga el SYN sin SYN-ACK; el backend pod-IP
completa el handshake y después decide la política.

**Cómo darse cuenta en 20 segundos:** un `curl -sk -w '%{http_code}
%{time_total}\n'` desde el pod al VIP vs al ClusterIP del mismo backend.
Si el VIP cuelga y el ClusterIP responde, no es la app ni la política: es
el hand-off. Confirmación fina: `cilium-dbg monitor --type trace` muestra
el SYN decorado `-> proxy port <n>` sin `SYN-ACK` ni veredicto.

**Por qué importa en este repo:** la convención
`docs/conventions/in-cluster-client-endpoints.md` deja de leerse como
castigo y pasa a ser arquitectura: Renovate ya lo hacía
(`RENOVATE_ENDPOINT` por ClusterIP), OIDC lo adoptó vía terminador
in-cluster con el mismo `iss`, y todo workload nuevo se diseña
ClusterIP-first con auditoría (`rg 'athanor\.local|192\.168\.100\.241'`
menos `HTTPRoute`/`Gateway`/`hostname:`). Lo que se pierde es real pero
chico: doble direccionamiento (browser al nombre, pod al ClusterIP),
features L7 del Gateway no vistas en el path interno, y un terminador TLS
extra donde el `iss` debe preservarse byte por byte. Precio menor que un
bus interno que cuelga.
