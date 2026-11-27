# El port-forward efímero no es infraestructura; la ruta declarativa sí

## Contexto

2026-11-12, worktree `fix/openbao-agent-access` sobre `forgejo/main 010a4f75`.
El operador lo midió así: los agentes le preguntan "¿podés hacer vos el
`k port forward`?" **más de 15 veces por día**, y el flujo agéntico se frena cada
vez. El comando del pedido literal:
`k port-forward -n openbao svc/openbao-openbao 8200:8200 &`.

La causa no era el cluster. Era el mensaje. `mise.toml:92-93` fija
`BAO_ADDR = "http://127.0.0.1:8200"` como default de repo, y varios `die` de
troubleshooting cerraban con "check … that the OpenBao port-forward is up"
(`scripts/gh-harness.sh:376`, `scripts/gt-harness.sh:104`,
`scripts/host-mint.sh:160`). Un agente que leía ese mensaje le pedía al humano
levantar el túnel — mientras la ruta declarativa ya estaba en git y ya
respondía.

## La sorpresa

Hay tres maneras de alcanzar el mismo servicio y **sólo una es
infraestructura**, en el sentido de "está en el repo, se revisa en un PR y no
depende de que un humano abra una terminal":

| Vía | Qué es | Dónde vive | Cómo falla |
|---|---|---|---|
| Túnel efímero (`kubectl port-forward`) | proceso en la workstation que habla con el apiserver del cluster | la shell que lo lanzó | muere con la terminal; uno por consumidor; pide acción humana |
| Ruta declarativa (`HTTPRoute`) | Envoy del `internal-gateway` en el nodo + DNS interno | git | nada que un humano tenga que hacer; el fallo se arregla en la ruta |
| Tailnet (headscale + `tailscale`) | malla privada por dispositivo | server en `apps/headscale/`, cliente por node | requiere enrolar el dispositivo (`--accept-routes`, exit-node); no resuelve para pods ni para un host no enrolado |

La ruta existía desde antes de este análisis: `HTTPRoute openbao`
(`infrastructure/controllers/core/security/openbao/base/networking/route-http.yaml:4-30`),
namespace `openbao`, hostname `bao.athanor.local`, parent
`internal-gateway`/`kube-system`/`websecure`, backend `openbao-openbao:8200`. El
DNS es el wildcard `*.athanor.local → 192.168.100.241`
(`docs/conventions/dns-subdomains.md:19-20`), servido por Blocky en `.242`, y el
TLS es el wildcard interno — `-k` nunca hace falta. `cnp-openbao-ui-gateway-ingress`
(`infrastructure/controllers/core/security/openbao/base/networking/cnp.yaml:199`)
es la política que admite ese ingreso.

O sea: la respuesta al "¿me levantás el forward?" era "no, cambiá `BAO_ADDR`".

Verificado por efecto el 2026-11-12, con **ningún forward levantado** (detalle en
`odd/openbao-agent-access/handoff/t2-verification.md`):

- `dig @192.168.100.242 bao.athanor.local` → `192.168.100.241`; TCP 443 abierto.
- `curl -sS https://bao.athanor.local/v1/sys/health` → `200` **sin** `-k`
  (`sealed:false`, `version 2.6.2`).
- `BAO_ADDR=https://bao.athanor.local bao status` → `Sealed false`, HA enabled.
- Un `HEAD` inicial devolvió `503` y el siguiente `200`: flap de Envoy
  (`x-envoy-upstream-service-time: 7131`), no una caída. Se reintenta una vez; no
  se declara outage ni se levanta un túnel por eso.

## Por qué no hay unidad permanente de port-forward

Promover el túnel a `systemd`/OpenRC es la salida obvia y es una regresión, por
cuatro razones concretas:

1. **Duplica la superficie de acceso.** `port-forward` autentica con la
   credencial kube del humano y proxya *cualquier* puerto del Service; una unidad
   permanente deja ese canal abierto sin que nadie lo haya revisado. La ruta, en
   cambio, es un objeto de Gateway API que pasa por el mismo Envoy, la misma CNP y
   el mismo TLS que el resto del cluster.
2. **Es estado que nadie reconcilia.** La unidad vive en la workstation, no en
   git: no la ve Flux, no la ve un `kubectl get`, no la ve el review. Si el pod de
   OpenBao se recrea, la unidad se queda reconectando en silencio.
3. **Esconde el fallo real.** Un túnel que sobrevive a los reinicios convierte
   "la ruta está rota" en "anda igual"; el síntoma se descubre recién cuando la
   ruta hace falta para otra cosa (un consumidor en otro host, un pod).
4. **Y no es el patrón de la casa.** La doctrina ya dice: Tofu provisiona,
   GitOps reconcilia. Un forward permanente no es ninguna de las dos.

## Qué hacer la próxima vez

1. **Ruta primero.** Cualquier `die`/troubleshooting de OpenBao nombra
   `BAO_ADDR=https://bao.athanor.local` como primer movimiento y el
   `kubectl port-forward` como break-glass, nunca al revés. El mensaje es el
   arreglo: si el texto manda al humano a abrir un túnel, el agente va a pedir el
   túnel.
2. **Regla de umbral para cualquier servicio, no sólo OpenBao.** Si un acceso
   manual se repite **más de 5-10 veces por día**, no se automatiza el acceso
   manual: se **promueve a ruta declarativa privada** (HTTPRoute/GRPCRoute sobre
   el gateway interno + DNS wildcard + CNP que admita el ingreso). Por debajo de
   ese umbral, efímero y documentado — un túnel ocasional es honesto; uno
   permanente es deuda. **Nunca** `systemd`/OpenRC port-forward.
3. **Break-glass se queda corto y se nombra.** El forward sigue disponible para
   cuando la ruta misma está caída, con el `BAO_ADDR` de loopback explícito y el
   motivo escrito al lado (`mise run cluster:bao-auth` + forward, no un hábito).
4. **El default de `[env]` es metadata, no client config.** Cambiar
   `BAO_ADDR`/`VAULT_ADDR`/`TF_VAR_*` en `mise.toml:92-95` toca Tofu/PKI y pide su
   propio ADR; por eso esta tanda arregló sólo los mensajes y las guías.
5. **Lo que queda efímero, por decisión.** El relay de Hubble (`:4245`, sin
   `GRPCRoute`, CNP que admite sólo `hubble-ui`) y el S3 de RustFS (su hostname
   resuelve al console `:9001`, no a la API) siguen con túnel: no pasan el umbral
   y no tienen ruta que promover.
