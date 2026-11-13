---
tags: [RSS]
---

# Un pod no tiene ruta al Gateway interno, y `world` en el 443 no la abre

**Resumen (para RSS):** el re-land del OIDC de Forgejo cayó el forge una segunda
vez, y esta vez el error no era del CLI: el pod no puede alcanzar el VIP del
Gateway interno. DNS, CA y flags estaban bien. Lo único que falla es el TCP, y
la política cero-confianza no lo abre con `toEntities: [world]`.

## Contexto

2026-11-13, merge del re-land del OIDC de Forgejo (el primer intento está en
`2026-11-13-init-cli-render-vs-runtime.md`). El forge se cayó otra vez:

- pod `Init:CrashLoopBackOff`, HelmRelease `Ready=Unknown` con
  `Running 'upgrade' action with timeout of 10m`;
- `https://forgejo.athanor.local/api/healthz` → **503**.

El init container `configure-gitea` murió con, textual:

```
Failed to create OpenID Connect Provider with name 'Authelia' with url
'https://auth.athanor.local/.well-known/openid-configuration':
Get "https://auth.athanor.local/.well-known/openid-configuration":
dial tcp 192.168.100.241:443: i/o timeout
```

Fijate en la forma: no es un error de TLS, ni de 404, ni de provider rechazado.
Es un `dial tcp` sin respuesta: el SYN no volvió.

## Lo que NO era la causa (verificado, uno por uno)

1. **DNS.** El nombre resolvía a `192.168.100.241`. La cadena CoreDNS stub →
   blocky → VIP funciona.
2. **CA.** El Secret `athanor-homelab-root-ca-bundle` existía en el namespace.
3. **Mount y trust store.** El mount de la CA y `SSL_CERT_FILE` /
   `REQUESTS_CA_BUNDLE` estaban presentes en los **cuatro** contenedores
   (`init-directories`, `init-app-ini`, `configure-gitea`, `forgejo`).
4. **CLI.** Aceptó `--provider "openidConnect"` y `--auto-discover-url` sin
   quejarse (el trap del intento anterior ya estaba cerrado).

Descartado todo eso, queda un solo elemento fallando: **el camino TCP desde el
pod hasta el VIP del Gateway interno en :443**.

## La sonda: cómo se mide esto sin mentirse

Receta reutilizable, porque es fácil de hacer mal y el resultado mal hecho se lee
como si fuera un dato:

```bash
kubectl -n forgejo run probe --rm -it --image=nicolaka/netshoot --restart=Never \
  --labels='app.kubernetes.io/name=forgejo' \
  --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"seccompProfile":{"type":"RuntimeDefault"}},
    "containers":[{"name":"probe","image":"nicolaka/netshoot",
      "command":["nc","-z","-w","5","192.168.100.241","443"],
      "securityContext":{"allowPrivilegeEscalation":false,"readOnlyRootFilesystem":true,
        "capabilities":{"drop":["ALL"]}}}]}}'
```

Tres condiciones, y las tres importan:

1. **PodSecurity `restricted:latest`.** Un `kubectl run` con el security context
   por defecto es **rechazado** en el namespace. El pod necesita `runAsNonRoot`,
   `seccompProfile: RuntimeDefault`, `allowPrivilegeEscalation: false`,
   `capabilities.drop: ["ALL"]` y `readOnlyRootFilesystem: true`. Un rechazo del
   admission controller no es un resultado de red: no lo cuentes como "bloqueado".
2. **Las labels son la política.** Para heredar el egress del workload, la sonda
   **debe** llevar las labels del `endpointSelector` de su
   `CiliumNetworkPolicy` — acá `app.kubernetes.io/name: forgejo`. Una sonda sin
   esas labels corre con otra identidad, la CNP no la alcanza, y el resultado es
   un **falso negativo** con cara de medición.
3. **Un puerto abierto en la CNP no es el puerto que probaste.** Verificá que el
   `toPorts` cubra el puerto de la prueba antes de concluir nada del resultado.

## Qué midió la sonda

- `nc -z 192.168.100.241 443` desde el pod con las labels de Forgejo →
  **bloqueado**, con la CNP permitiendo `toEntities: [world]` en 443.
- Sigue bloqueado después de agregar `host` y `remote-node` a las entidades.
- `authelia-authelia.authelia.svc.cluster.local:9091` también bloqueado — eso es
  **esperado**: la CNP sólo permitía 443. Es el control que dice que la sonda
  estaba midiendo política y no incomunicación total.

Conclusión: **el camino pod → VIP del Gateway interno no está abierto bajo la
baseline cero-confianza, y la identidad destinataria no es la que se adivinó.**
El veredicto se cierra con `cilium-dbg policy trace`, no por inferencia: `world`,
`host` y `remote-node` fueron hipótesis, y las tres quedaron refutadas por
medición.

## Propuesta (NO probada — no la trates como fix)

Mapear el nombre del issuer al **ClusterIP del Gateway interno** con
`hostAliases`, de modo que la cadena del issuer y el certificado queden idénticos
y desaparezca la dependencia de L2/VIP; la CNP entonces permite ese ClusterIP en
443.

Por qué no está probada: el ClusterIP no es el VIP, y el salto ClusterIP →
Gateway tiene su propia política y su propio balanceo. **Se prueba con un pod de
sonda con las labels antes de cualquier merge** (ver la receta de arriba). Hasta
entonces es una hipótesis con forma de fix, que es la categoría más peligrosa
para mergear.

## El límite de k3d

El lane `k3d-local-dev` instala Cilium pero **no instala Cilium Gateway** — la
limitación se cita en el skill como *no Cilium Gateway*, y es literal: no hay
Gateway que alcanzar. Por eso puede validar, y de hecho valida:

- que el chart renderiza,
- que el CLI acepta los flags,
- la sintaxis de la CNP (`cilium-dbg preflight validate-cnp`).

Lo que **nunca** puede probar es un datapath pod → Gateway: no hay Gateway que
alcanzar. Cualquier cambio cuya prueba sea "un pod llega al gateway" **no se
puede cerrar en k3d**. Decirlo temprano cuesta una frase; descubrirlo al final
cuesta el incidente.

## Vuelta atrás que funcionó

```bash
flux suspend helmrelease -n forgejo forgejo
helm rollback forgejo-forgejo 24
# ... land del fix ...
flux resume helmrelease -n forgejo forgejo
```

Verificado post-rollback: pod 1/1, `healthz` 200. El `suspend` va primero: sin
él, Flux vuelve a aplicar la revisión rota entre el rollback y el fix. Es
intervención manual — el `HelmRelease` no tenía `upgrade.remediation`, así que el
"solo vuelve" de S1 no existía.

## Qué hacer la próxima vez

**Un cambio que toca el camino de arranque de un workload se prueba con una
conexión end-to-end desde un pod que lleva las labels de ese workload, antes del
merge.** `helm template`, `kustomize build` y un chequeo de sintaxis de CNP en k3d
son pruebas de forma, no de conectividad. Si el arranque necesita la red, la
prueba es una conexión, no un render.

Corolario de tiempo: para un workload `Recreate`, un `upgrade.timeout` de 10m con
`remediation.retries: 3` son ~40 minutos hasta el rollback automático. El número
que gobierna es el **time-to-rollback**, y debe caber en la tolerancia del
workload (ver `2026-11-13-recreate-es-la-estrategia-honesta.md`).

## Operator's words

[ ]

## Método de veredicto (corregido el mismo día)

El primer intento de veredicto usó `cilium-dbg monitor --type drop` filtrando por la IP y **no imprimió
nada**, aunque la conexión fallaba. Conclusión: las denegaciones por política no aparecen como *drop*
de datapath, aparecen como **veredicto de política**. El comando correcto es

```
kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg monitor --type policy-verdict
```

y hay que leerlo **con la regla candidata aplicada**: sin la regla de egress en el CNP, el resultado es
«bloqueado» por default-deny y no distingue «la regla no alcanza» de «no hay regla». Segunda medición
del mismo día, ya con el revert aplicado, confirmó ese falso negativo: con el CNP sin sección `egress`,
el pod etiquetado no alcanza ni la VIP (`192.168.100.241:443`) ni el ClusterIP del gateway interno
(`10.43.249.204:443`), mientras el DNS (`:53`) sigue funcionando por el baseline.

Además, `cilium-dbg policy trace` **no existe en esta versión** del agente (sólo `get`, `selectors`,
`subject-selectors`, `wait`): cualquier plan que lo asuma está roto de entrada.

Regla para el próximo intento: aplicar la regla candidata, correr `policy-verdict`, conectar desde el
pod etiquetado, y recién entonces leer el resultado. Y registrar qué se midió con la regla puesta y qué
sin ella, porque las dos cosas se confunden fácil.

## Corrección de otro lane, medida en prod el mismo día

El método de arriba quedó incompleto, y conviene saber por qué antes de repetirlo. Medición del lane
`chore/k3d-dns-parity` sobre el clúster vivo, 2026-11-13 ~20:35Z, read-only, Cilium 1.20.4 (el pin de
producción):

```
$ cilium-dbg bpf lb list | rg '249\.204'
10.43.249.204:443/TCP (0)   0.0.0.0:0 (103) (0) [ClusterIP, l7-load-balancer] (L7LB Proxy Port: 18035)
10.43.249.204:0/ANY (0)     0.0.0.0:0 (0) (0)   [ClusterIP, non-routable]
10.43.249.204:9444/TCP (1)  10.42.197.245:8443/TCP (105) (1)

$ cilium-dbg service list | rg '249\.204'
102  10.43.249.204:80/TCP    ClusterIP  1 => 127.0.0.1:18035/TCP (active)
103  10.43.249.204:443/TCP   ClusterIP  1 => 127.0.0.1:18035/TCP (active)
104  10.43.249.204:2222/TCP  ClusterIP  1 => 10.42.209.60:2222/TCP (active)
105  10.43.249.204:9444/TCP  ClusterIP  1 => 10.42.197.245:8443/TCP (active)
```

**`:80` y `:443` no tienen backend pod**: el DNAT target es `127.0.0.1:18035`, el proxy Envoy del L7 LB.
Eso corrige tres cosas de lo que escribí más arriba:

- **No hay identidad de backend que nombrar.** `toEndpoints`, `toServices` y `toEntities: cluster` no
  matchean nunca ese destino: el egress del llamante se evalúa contra el ClusterIP y cae en `world`.
- **`--type policy-verdict` no alcanza para este destino**, porque la pata redirigida a
  `127.0.0.1:18035` no emite veredicto sobre la dirección del ClusterIP. Eso explica el "ni drop ni
  veredicto" que reporté: no significaba que la política estuviera bien, significaba que estaba
  mirando un flujo que no aparece ahí.
- Lo que sí matchea es una **lane de dirección**. Forma **vigente desde el merge `c5df5f20`** (PR #461)
  para DNS — mismo mecanismo, otro destino:

```yaml
    - toCIDRSet:
        - cidr: 10.43.0.0/16      # rango de Services de k3s; para un caller puntual, el /32
      toPorts:
        - ports:
            - port: "53"          # los puertos van entre comillas: `rg 'port: 53'` da vacío y miente
              protocol: UDP
            - port: "53"
              protocol: TCP
```

Reglas de forma: `toCIDRSet` sobre la dirección, `toPorts` **siempre** pinneado (una lane sin puertos es
un agujero), y la lane de identidad se deja **al lado**, no se reemplaza: si el destino es un Service con
backend pod real, la post-DNAT es la que matchea y conviene tener las dos.

Dos caveats al lado de la cita, porque los dos confunden:

- **Los pod IP de `:2222`/`:9444` se mueven** (rotaron con el incidente del forge ese mismo día). La
  clase L7 (`:80`/`:443` → sin backend) es estructural; la clase passthrough está atada a pods que ruedan.
- **`18035` no es `13042`.** `18035` es el proxy del L7 LB; `13042` es el redirect TPROXY del hop a
  backend (`ccnp-entity-ingress-gateway-envoy.yaml:12`). Son dos puertos distintos del mismo mecanismo.

Orden correcto para diagnosticar esto: `cilium-dbg monitor --type drop` y `--type trace` filtrados por
el **source port**, más `ip route get <dst>`. Regla que me costó tres intentos: **no autorizar política
contra un flujo que no ves en un veredicto** — primero hay que encontrar dónde se ve.

### Cómo se verifica que la lane entró (y cómo NO)

El par que vale como evidencia es un guard en RED antes y GREEN después, sobre los mismos datos: el
check fallaba con `exit=1` («lost the address lane») contra el `main` previo y pasó sin tocarlo cuando
entró `c5df5f20`. Eso prueba que el merge aplicó lo que se creía aplicado; un «ya lo mergeé» no prueba
nada, y ese día dos veces no coincidió con el estado real.

Medición post-merge, read-only:

- `cilium-dbg bpf policy get <endpoint de un workload>`: filas `cidr:10.43.0.0/16` en `53/TCP` y
  `53/UDP`, la lane de identidad intacta, y **ninguna fila con puerto 9153** — la superficie quedó
  acotada a `:53`.
- `cilium-dbg bpf policy get <endpoint de CoreDNS>`: `cidr:10.43.0.1/32` en `443` y `6443`, más `host`
  y `remote-node` intactas.
- 30 s de `policy-verdict`: 1005 flujos DNS, **0 denies de `:53`** y **0 destinos en `10.43.x`** — la
  lane entró **cargada y sin estrenar**, porque producción sigue traduciendo el ClusterIP antes del
  chequeo.

**El método que no sirve**: probar «esto sigue cerrado» con un `wget` desde un pod vivo. Da timeout sin
veredicto y sin drop — la misma huella que me hizo perseguir un fantasma. La evidencia válida es el mapa
del endpoint (`cilium-dbg bpf policy get`): la lista de lo *permitido*, no una inferencia por timeout.

Atribución: mediciones y forma de la lane del lane `chore/k3d-dns-parity` — PR #461, **merge commit `c5df5f20`** (rama `81ff3049`),
su TIL `docs/til/2026-11-13-clusterip-evaluated-as-world.md` y la tabla de las cuatro formas
(`toEndpoints` / `toServices` / `toCIDRSet /16` / `/32`) en `odd/tasks/ccnp-dns-clusterip-lane.md` (L5).
La corrección de `toServices` también es suya; este TIL la citaba mal.
