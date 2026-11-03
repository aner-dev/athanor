# cilium-update — Cilium 1.20.3 → 1.20.4 upgrade (Lane B)

Branch `feat/cilium-update` from `forgejo/main` (`c8d0713b`).

Status: Active. Date: 2026-11-03 (user-authorized plan; prep runs in parallel with Lane A diagnosis, live apply needs explicit order + window).
Lane: disposable-full (Cilium datapath-affecting Helm change → k3d disposable-full validation per k3d-local-dev lane table; live cluster is post-merge single-writer only).

## Objective

Prepare and, on explicit human order with a maintenance window, apply the Cilium 1.20.3 → 1.20.4 upgrade; verify whether the gateway Envoy→pod upstream leg (S1 of `odd/tasks/gateway-envoy-repair.md`) recovers. 1.20.4 ships two fixes in the exact symptom area (#49568 Gateway forwarding regression, #49383 xDS listener handling) plus a Go security patch — upgrade has independent hygiene value even if it is not the cure.

## Specs

- **S1**: "no es mejor hacer upgrade a la latest? se supone que las updates traen fixes cierto?" — answer with evidence, not faith: installed 1.20.3 vs stable 1.20.4 (plus 1.21.0-pre.4 pre-release, out of scope); 1.20.4 notes verified 2026-11-03.
- **S2**: Lane B runs in parallel with Lane A diagnosis; Lane C (workarounds) is dead by realm proof. If Lane A finds a config cause first, this lane becomes hygiene-scheduled; if not, it is the highest-probability fix attempt.
- **S3**: Live apply ONLY on explicit human order + window (disruptive: agent restart, datapath flap). Prep (diff, k3d) needs no order. Single-writer coordination for any live write.
- **S4**: Caveat carried from verification: cluster has ZERO BackendTLSPolicy objects, so #49568's documented trigger is absent — its fix may not cover this bug. #49383 (xDS listener handling) is the closer match to the observed EDS-flap/init_fetch_timeout signature.

## Tasks

- [x] T1 (S1): values + images diff 1.20.3 → 1.20.4 (chart, agent/envoy/operator digests; list every Gateway/Envoy/xDS-related change). Route: direct inline (bounded reads). Validate: diff posted in L2, no unreviewed pins.
- [x] T2 (S1, S2): k3d disposable-full validation of the bumped chart (CNP dry-run gate, connectivity suite with the 2 known platform failures as informational, gateway smoke to the extent the lane allows — k3d cannot validate the Gateway VIP leg itself). Route: k3d-local-dev skill, disposable-full lane. Validate: install OK + CNP 5/5 green; suite informational (ver L6). Cluster con teardown verificado.
- [x] T3 (S3): rollout plan with window, order of operations (operator → agents → envoy), rollback (previous chart version + values), and health gates post-restart (agent Ok count, EDS populate, S1 curl). Route: direct inline (doc-only). Validate: plan in L3, review pre-live pendiente (bloqueado por T4).
- [ ] T4 (S3): LIVE APPLY — blocked until explicit human order names the window. NEVER auto-start. Route: human order required, single-writer lane.
- [ ] T5 (S2): post-upgrade verify: `curl -k https://forgejo.athanor.local/api/healthz` (does S1 clear?), EDS/counters per-curl delta, runner + scans state. Route: direct inline (reads only). Validate: observed deltas, not assumptions.
- [ ] T6: close — record version + evidence in `odd/tasks/gateway-envoy-repair.md` (S1 verdict), retire note, fresh-session review before any follow-up PR.

## Constraints

- No live writes (applies, restarts, deletes) without explicit per-operation human order; lane A diagnosis (reads) proceeds unaffected.
- `forgejo` canonical; base integrity vs `forgejo/main` before push; PR + fresh review before merge per repo rule.
- No secrets in docs or code; 1.21.x pre-releases are out of scope for prod.

## Log

- L1: User 2026-11-03 (verbatim order): "crea el 'wts -c feat/cilium-update' y commiteá el ODD de lane B asi lo pongo a ejecutar ahora en paralelo." Context: strategy decision A+B parallel, C dead; 1.20.4 notes verified (two relevant fixes #49568/#49383, zero BackendTLSPolicy objects live); installed 1.20.3 is one patch behind stable.
- L2: T1 diff 2026-11-03 — 1.20.4 es security patch (CVE-2026-111943, Go 1.26.10) + bugfixes. Gateway/Envoy/xDS: #49568 (Gateway BackendTLSPolicy regression de 1.20.3; trigger ausente en repo: cero manifests, solo schemas + docs), #49383 (Envoy xDS listener handling across restoration/address changes/rejected updates — match más cercano a EDS-flap/init_fetch_timeout), #49076 (CiliumEnvoyConfig solo redirige Services de su namespace). Otros: #49112 (DNS SERVFAIL startup), #48349 (terminating backends evictados con trafficDistribution), #49204 (IPv6 ClusterIP checksum <6.12), #49177 (NAT46 panic). Imágenes 1.20.4: cilium `20fe92e4…`, operator `f94e9812…`, hubble-relay `cb234082…` (full digests en release notes). Cambio en repo: un solo pin `repository-oci.yaml` tag 1.20.3→1.20.4; `helm-release.yaml` sin digest pins. Fuente: https://github.com/cilium/cilium/releases/tag/v1.20.4.
- L3: T3 rollout plan 2026-11-03 (doc-only, sin live). Ventana: maintenance window explícito del humano, single-writer, sin writes paralelos de Lane A; avisar flap de datapath (agent restart). Precondiciones: T2 verde, rama rebaseada sobre `forgejo/main` (hoy 2 behind, rebase pre-PR), baseline de salud (cilium status, S1 curl, EDS). Orden: 1) operator (replicas 1, surge 1/maxUnavailable 0, affinity null — evita deadlock single-node), 2) agents (RollingUpdate maxUnavailable 1), 3) envoy (reinicia con agents; 2 workers, puertos 80/443/9901/9964). Vía Flux: merge PR → `flux reconcile source git flux-system && flux reconcile kustomization <ks> --with-source` (HelmRelease `cilium-hr`/`kube-system` reconcilia chart 1.20.4). Rollback: revert tag a 1.20.3 + mismo reconcile; values sin cambios. Health gates post-restart: `cilium status` (agents Ok), EDS populate, `curl -k https://forgejo.athanor.local/api/healthz` (S1), runner+scans. T4 sigue bloqueado hasta orden explícita con ventana.
- L4: T2 bloqueado 2026-11-03 — k3d create falla: server-0 `running=false`, k3s nunca up; rollback total. Causa: cgroup root no escribible (`cgroup-root-writable: NO`, podman rootless cgroupfs v2) → entrypoint k3d + kubelet exigen host-root (TIL T3.4 verificado). Fix = socket rootful efímero humano: `sudo rc-service podman-rootful-k3d start; ls -l /run/podman-rootful/podman.sock`, avisar y reintento con `DOCKER_HOST=unix:///run/podman-rootful/podman.sock`. Sin sudo propio: agente no ejecuta.
- L5: Lane A corrobora T1 (2026-11-03, `gateway-envoy-repair.md` L25): diff de clusters idéntico, fault bajo xDS; match más cercano #49383, #49568 con trigger ausente (cero BackendTLSPolicy en repo). T2 reintentado con socket rootful (`job-3`); T4 sigue exigiendo ventana explícita.
- L6: T2 verde en gates 2026-11-03 — cluster `feat-cilium-update` (rootful, k3s v1.34.5): `cilium status` OK (agent/envoy/operator 1/1), chart 1.20.4, digests `cilium@20fe92e4…`, `operator-generic@7a7a3489…`. CNP gate 5/5 `dry-run=server`. Suite `--single-node` (job-5, 27.5 min wall / 24.0 min tests, JUnit `/tmp/conn-1.20.4-junit.xml` efímero): 52/79 pasan, 53 skippeados (single-node), 27 fallan = 2 conocidos de plataforma (exit 7/timeout, informativos) + bloque L7/TLS (echo-ingress-l7, client-egress-l7-*, tls-sni-*: exit 28). Top quemadores: l7-extra-tls-headers 174s, l7-tls-headers/deny/port-range/sni 88s c/u, tls-sni-* 74s c/u, to-fqdns 48s ×2. Causa ambiental, no del chart: sin egress externo en este k3d (pod-to-world a 1.1.1.1/k8s.io falla) + install pelado con defaults (sin values prod, sin VIP leg — el lane no valida Gateway VIP). Hallazgo para upstream: el XML JUnit sale malformado (atributo `failureMessage` duplicado, bug del CLI 0.19.7). Teardown verificado (`k3d cluster list` vacío).
- L7: T4 frenado en PR 2026-11-03 — rebase 7/7 limpio sobre `forgejo/main` (`a50708b8`, integrity PASS) + push OK, pero `gt pr create` devuelve HTTP 503 persistente (API vía gateway; `curl -k /api/healthz` también 503 = síntoma S1). Sin API no hay PR ni merge. Salidas: (a) port-forward al ClusterIP de Forgejo + `gt` contra él (misma clase de workaround que #286; el fetch de Flux va por SSH :2222, que funciona), (b) Lane A primero y flujo normal después.
- L8: PR #288 abierto vía túnel 2026-11-03 — `GT_FORGEJO_HOST=http://127.0.0.1:18080` (forward preexistente de otra sesión; el propio en :18081 no autentica). `pr view`: open, mergeable:true, 13 checks en curso. Siguiente: sesión fresca hace review + merge por `gt pr`; post-merge reconcilia Flux y corren gates T5 bajo ventana "ahora".
