# Handoff T4 — TIL del análisis port-forward vs ruta declarativa

Archivo creado: `docs/til/2026-11-12-port-forward-vs-declarative-route.md`
(título: "El port-forward efímero no es infraestructura; la ruta declarativa sí").

## Qué registra (S7)

- **Contexto**: el pedido verbatim del operador — más de 15 asks de
  `k port-forward -n openbao svc/openbao-openbao 8200:8200 &` por día — y la causa
  real: `mise.toml:92-93` fija `BAO_ADDR=http://127.0.0.1:8200`, y los `die` de
  `scripts/gh-harness.sh:376`, `scripts/gt-harness.sh:104`,
  `scripts/host-mint.sh:160` cerraban culpando al forward.
- **Las tres vías**, en tabla: túnel efímero (`kubectl port-forward`, muere con la
  shell, uno por consumidor), ruta declarativa (`HTTPRoute openbao` en
  `route-http.yaml:4-30` + DNS wildcard `dns-subdomains.md:19-20` + TLS interno) y
  Tailnet (headscale/`tailscale`, requiere enrolar el dispositivo y no resuelve
  para pods).
- **Evidencia por efecto** copiada de
  `odd/openbao-agent-access/handoff/t2-verification.md`: `dig` `.242` → `.241`,
  TCP 443 abierto, `GET /v1/sys/health` `200` sin `-k` (`sealed:false`,
  `version 2.6.2`), `bao status` → `Sealed false` sin forward, y el `503`→`200`
  inicial documentado como flap de Envoy (`x-envoy-upstream-service-time: 7131`),
  no como outage.
- **Por qué no hay unidad permanente de port-forward**: duplica la superficie de
  acceso (la credencial kube proxya cualquier puerto del Service), es estado que
  nadie reconcilia (no está en git, no lo ve Flux), esconde la ruta rota, y no es
  el patrón Tofu-provisiona/GitOps-reconcilia.
- **Regla de umbral**: si un acceso manual se repite más de 5-10 veces por día, se
  promueve a **ruta declarativa privada** (ruta + DNS wildcard + CNP que admita el
  ingreso); por debajo, efímero y documentado; **nunca** `systemd`/OpenRC
  port-forward.
- **Lo que queda efímero por decisión**: el relay de Hubble (`:4245`, sin
  `GRPCRoute`, CNP sólo `hubble-ui`) y el S3 de RustFS (su hostname resuelve al
  console `:9001`, no a la API).

Tono: secciones `## Contexto` / `## La sorpresa` / `## Qué hacer la próxima vez`,
evidencia `archivo:línea`, cero valores de secretos (S8). Sin tag `[RSS]` y sin
`## Operator's words`: el archivo no es RSS-intended (regla en
`docs/til/README.md`).

## Pendiente fuera de superficie

`docs/til/README.md` mantiene el índice alfabético de TILs y **no incluye** el
archivo nuevo. Ese README no está en las allowed edit surfaces de T4, así que no
se tocó: queda para el controller, en la misma pasada de commit, agregando
`- 2026-11-12-port-forward-vs-declarative-route.md` en la sección `## Index`.

## Verificación

Sin runner determinista (documento de prosa): excepción declarada en el plan.
Chequeo estructural aplicado: el archivo tiene H1, las tres secciones del
contrato de TIL, y sus referencias `archivo:línea` fueron verificadas contra el
árbol (`route-http.yaml:4-30`, `dns-subdomains.md:19-20`, `mise.toml:92-93`,
`cnp.yaml:199`).
