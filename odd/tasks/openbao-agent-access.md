# openbao-agent-access — Usar la ruta declarativa bao.athanor.local en harness y skills

El harness y los skills asumen `127.0.0.1:8200` + port-forward manual aunque ya existe `HTTPRoute bao.athanor.local` por `internal-gateway:websecure`; los agentes se frenan pidiendo el forward a mano.

Status: Active. Date: 2026-11-12 (last Status change).

Branch `fix/openbao-agent-access` from `forgejo/main` `010a4f75`. Delivery: `ask-on-risk`. Test runner: `bash + dig/curl/kubectl read-only + scripts/check-odd-plan.sh`.
Lane: none (el diff toca harness workstation + skills + docs, sin manifests de cluster; la validacion son probes read-only en vivo + gates de repo, no lifecycle de cluster).

## Specs

- **S1** Ruta declarativa ya presente: `HTTPRoute openbao` en `infrastructure/controllers/core/security/openbao/base/networking/route-http.yaml` con hostname `"bao.athanor.local"`, parent `internal-gateway`/`kube-system`/`websecure`, backend `openbao-openbao:8200`. Check: `kubectl -n openbao get httproute openbao` con `status.parents[].conditions` en `True` + `curl -sS https://bao.athanor.local/v1/sys/health` → `200` sin `-k`.
- **S2** Verbatim usuario: `"k port-forward -n kube-system svc/hubble-relay 4245:80"` — Hubble relay gRPC se queda efímero (punto 2 del usuario: `"2: ok."`). Check: no se crea `GRPCRoute` ni listener nuevo para `:4245`; la CNP de relay sigue admitiendo solo `hubble-ui`.
- **S3** Verbatim usuario: `"k port-forward -n openbao svc/openbao-openbao 8200:8200 &"` + `"Sucede mas de 15 veces por dia!"` — el flujo agéntico no debe pararse por este forward. Check: `BAO_ADDR=https://bao.athanor.local bao status` da `Sealed false` sin forward levantado.
- **S4** Verbatim usuario: `"1: ok, entonces supoongo que debemos cambiar el harness y agentic skills para señalar ese YA presente openbao pathway"` + `"ya que los agentes estan TODO EL TIEMPO preguntandome si puedo hacer YO el 'k port forward', perdiendo muchisimo tiempo"` + `"La idea es que el flujo agentico NO se pare."` + `"Que debemos cambiar entonces?"`. Check: ningún `die`/troubleshooting vuelve a mandar al humano a levantar el forward a mano como primer movimiento; cada mensaje nombra la ruta como opción primaria y el forward queda como break-glass.
- **S5** Verbatim usuario: `"3: perfecto."` — Hubble se mantiene como está, sin cambios en este track.
- **S6** Verbatim usuario: `"4: si, vertifica todo, testea deeply."` (sic, con `vertifica`). Check: probes por efecto `dig @192.168.100.242 bao.athanor.local` → `192.168.100.241`, `TCP 443 open`, `curl` con y sin `-k`, `bao status` vía ruta, `hubble.athanor.local` documentado como fuera de alcance.
- **S7** Verbatim usuario: `"5: crea una dpocs/research y/o docs/til sobre este port-forwarding analysis & learning"` (sic, con `dpocs`). Check: un `docs/til/2026-11-12-*.md` que registra el análisis port-forward vs ruta declarativa vs Tailnet.
- **S8** Constraints: no se imprimen valores de secretos (SOPS, `.sops.yaml`, `Secret .data` solo por nombre); no se fetchea root token sin autorización explícita por operación; no se toca `tofu/openbao/*/variables.tf`, `pki.tf` ni defaults de `mise.toml:[env]` sin ADR (son metadata de PKI/Terraform, no client config); un solo documento vivo en la rama; commits `GPG-signed + Signed-off-by`, autor = operador humano, sin `Co-Authored-By` de IA.

## Tasks

- T1 [x] S4 — Mapear harness + skills que piden port-forward. Route: delegated (3 scouts explore, solo evidencia). Handoff: subagent tasks mwduxk96-1-xk8w + mwduxk99-2-tj2z + mwduxk9b-3-hjk6.
- T2 [x] S1, S6 — Verificar ruta bao.athanor.local por efecto. Route: inline (probes read-only). Evidence: `dig @192.168.100.242 bao.athanor.local` → `192.168.100.241`; `TCP 443 open`; `GET /v1/sys/health` → `200` sin `-k` (`sealed:false`, `version 2.6.2`); `BAO_ADDR=https://bao.athanor.local bao status` → `Sealed false`; `HEAD` inicial `503` luego `200` (flap Envoy documentado, no bloquea); `hubble.athanor.local` → `192.168.100.241` pero UI `503` (fuera de alcance, relay se queda efímero S2).
- T3 [ ] S3, S4, S8 — Redirigir harness + skills a la vía declarativa (mensajes + docs, sin cambiar defaults de Tofu/PKI). Route: delegated (bounded worker). Commit: pendiente.
- T4 [ ] S7, S8 — Crear TIL port-forward analysis & learning. Route: delegated (mismo worker, mismo comportamiento). Commit: pendiente.

## Log

- L1 (user, verbatim, 2026-11-12): "1: ok, entonces supoongo que debemos cambiar el harness y agentic skills para señalar ese YA presente openbao pathway; ya que los agentes estan TODO EL TIEMPO preguntandome si puedo hacer YO el 'k port forward', perdiendo muchisimo tiempo. La idea es que el flujo agentico NO se pare. Que debemos cambiar entonces? 2: ok. 3: perfecto. 4: si, vertifica todo, testea deeply. 5: crea una dpocs/research y/o docs/til sobre este port-forwarding analysis & learning"
- L2 (decision, 2026-11-12): Worktree `fix/openbao-agent-access` creado desde `forgejo/main 010a4f75` (rama nueva = privada, sin upstream; regla update-strategy.md #4: rebase permitido, sin force-push). Tres scouts read-only completos: (a) harness `mise.toml:92-95` default loopback heredado por todo + `tofu/openbao/production/variables.tf:4`, `pki.tf:75-76`, `.teller.yaml:10` en el mismo loopback; tareas `gh-agent:17-18`, `gt-agent:13-14`, `podman-login-forgejo:15-16,52`, `bao-verify:31`, `bao-auth` sin address handling; harnesses `gh-harness.sh:376,457`, `gt-harness.sh:104,184`, `host-mint.sh:160,417`, `host-seed.sh:160` con `die` que culpa al forward; (b) skills: único comando explícito `pki-rotation/SKILL.md:48`, resto asume forward caído (`gh-core:231`, runbook `:385`) o calla (`bao-operator`, `vault-batch`); `host-credential-standard.md:59-69` sin columna address/route; (c) ruta declarativa confirmada `route-http.yaml:11-31`, CNP `cnp-openbao-ui-gateway-ingress`, DNS wildcard `*.athanor.local → .241` (`dns-subdomains.md:19-20`), TLS `athanor-internal-wildcard-tls`; relay gRPC `:4245` sin `GRPCRoute` y CNP solo-`hubble-ui` (S2 se queda efímero). Verificación por efecto: DNS/TCP/TLS/GET/`bao status` verdes (detalle en T2); no se tocó `main`, no se imprimieron secretos, no se fetcheó root token.
- L3 (evidence, 2026-11-12): T1 mapping cerrado, handoff en odd/openbao-agent-access/handoff/t1-mapping.md con la evidencia archivo:linea de los 3 scouts.
- L4 (evidence, 2026-11-12): T2 verificacion por efecto cerrada, handoff en odd/openbao-agent-access/handoff/t2-verification.md (dig .242 hacia .241, TCP 443 open, GET 200 sin -k, bao status Sealed false).
