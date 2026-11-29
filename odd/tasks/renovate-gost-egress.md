# renovate-gost-egress — sidecar gost para el egress externo de Renovate

Objetivo: darle a Renovate salida a internet sin FQDN (plataforma L2 rota,
recovery lane abierto): sidecar gost con egress toEntities:world + HTTP_PROXY
en el CronJob, molde exacto de miniflux-gost (probado en prod hoy).
Parent track: odd/tasks/renovate-token-scope.md (Status: open). Branch
`fix/renovate-gost-egress` desde `forgejo/main`. Superficies disjuntas de otros lanes.

## Specs

- **S1** Pedido usuario verbatim: "si, armalo y ejecuta y cerra el #1132 como dijiste"
- **S2** Pedido usuario verbatim (origen): "aun asi, tengo 'gost' y HAProxy proxies! fijate si ellos lo arreglan, y/o tailnet"
- **S3** Evidencia que lo pide: run 15:23 aborta en `index.docker.io` socket error (exit 7, external-host-error); probe+Hubble: SYN DENIED policy-verdict:none a docker.io Y github.com (FQDNs allowlisteados en papel); control en kube-system también denegado → default-deny + mapa FQDN nunca poblado (sin rules.dns no hay redirect; con rules.dns el proxy es blackhole — recovery S4-S5).
- **S4** Molde probado: apps/miniflux/base/helm-release-gost.yaml (gogost/gost:3.3.3 digest-pinned, Nano, ClusterIP :8888) + networking/cnp-gost.yaml (ingress desde app :8888, egress toEntities world :80/:443, sin FQDN en ningún lado) + lane app→gost en cnp.yaml + HTTP_PROXY en app. Tailscale/HAProxy descartados: exit-node rutea el host (cirugía mayor), HAProxy es edge de entrada (forma equivocada).
- **S5** NO_PROXY cubre lo in-cluster (Forgejo ClusterIP probado directo, Belt) con fallback seguro: un NO_PROXY mal parseado igual funcionaría vía proxy (ClusterIP ruteable desde el pod gost). No se tocan los lanes toFQDNs existentes (quedan documentados para cuando el proxy vuelva; tráfico actual va al ClusterIP del sidecar).
- **S6** Restricciones: digest reuse verificado (no pin nuevo); Conventional Commits + `-S -s`; base `forgejo/main` + base-integrity; merge solo con token explícito; verify por run horario (debe pasar index.docker.io); nada de plataforma (L2 intacto para el recovery lane).

## Tasks

- T1 (S4,S6) HelmRelease renovate-gost + CNP par + lane renovate→gost + proxy env en CronJob. Route: inline. Commit: work-unit 1 con doc.
- T2 (S6) Validar: kustomize build + kubeconform + base-integrity. Route: inline. Commit: n/a.
- T3 (S6) PR + CI verde + merge con token explícito. Route: inline. Commit: n/a.
- T4 (S5,S6) Verify horario + closeout token-scope (revoke 48, manifest row, lifecycle verified-by-effect, limpia lanes). Route: inline. Commit: work-unit 2 (segundo PR).

## Log

- L1 (2026-11-29, usuario verbatim): "si, armalo y ejecuta y cerra el #1132 como dijiste"
- L2 (2026-11-29): #1132 cerrado unmerged con comentario + rama borrada (-d).
