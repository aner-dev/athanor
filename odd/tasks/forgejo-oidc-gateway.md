# forgejo-oidc-gateway — re-land OIDC por la vía pública con CA + toCIDRSet

Re-lanzar el login OIDC de Forgejo por el issuer público en HTTPS a través
del Gateway interno, con la CA interna confiada en el pod y egress por
dirección. Parent track: `odd/tasks/forgejo-oidc-discovery.md` (A directa
refutada por 400, discovery derivado muerto porque el token también necesita
el issuer; #498 mergeado, #509 revirtió el bloque `oauth`).

Status: Active. Date: 2026-11-14.

Branch: `fix/forgejo-oidc-gateway`. Delivery: `ask-on-risk`. Test runner:
ninguno unitario; la prueba es **post-merge** (login completo con canje
token 200, nunca discovery 200). Lane: implementación en rama; prueba S2
post-merge por el lane `feat/authelia` con el humano.

## Problem

`configure-gitea` (init) corre `gitea admin auth add-oauth` server-side
desde el pod. Authelia deriva el issuer del request (`X-Forwarded-Proto`
contra `https://auth.athanor.local`), así que **ninguna pata server-side
puede ir por HTTP plano**: discovery y token mueren con 400. La única forma
viva es toda pata por HTTPS al issuer público vía Gateway interno, con CA
confiada en el pod y egress que nombre la dirección (el ClusterIP del
Gateway es un L7 LB sin backend pod: ningún selector lo matchea).

## Specs

- **S1** Toda pata server-side por HTTPS al issuer público. Check: `autoDiscoverUrl`
  y los tres endpoints del documento usan `https://auth.athanor.local`; cero
  `http://` en valores oauth/URLs.
- **S2** Proof = login completo post-merge. Check: `POST /api/oidc/token` 200
  con code real (o humano logueado y de vuelta). Discovery 200 no cuenta.
- **S3** Lane mínima + CA por values. Check: UN egress `toCIDRSet` al
  ClusterIP del Gateway en 443; label `trust.athanor.io/root-ca` + volúmenes
  + `SSL_CERT_FILE`/`REQUESTS_CA_BUNDLE` en TODOS los containers incluido
  `configure-gitea`, por values (nunca strategic-merge); `cilium-dbg preflight
  validate-cnp` verde antes del merge.
- **S4** Rollback probado. Check: vaciar `gitea.oauth` → "no oauth
  configuration... skipping" y el pod bootea; documentado en el PR.

## Tasks

- T1 [ ] Doc de la feature como commit #1. Route: inline.
- T2 [ ] Limpieza del diseño muerto (discovery/, dependsOn, toServices). Route: inline.
- T3 [ ] CA por values + namespace label. Route: inline.
- T4 [ ] Re-land `gitea.oauth` público + egress toCIDRSet. Route: inline.
- T5 [ ] Validación (kustomize, kubeconform, base-integrity) y PR. Route: inline; gate humano.

## Log

- L1 (user, verbatim, 2026-11-14): "si es trabajo tuyo, comunicate con el y retomalo, pero prefiero tener todo en 1 sesion para mas organzaitoon".
- L2 (decision, 2026-11-14): opción 1 (CA + toCIDRSet 10.43.249.204/32:443 + URL pública) retomada en esta sesión; handoff del lane `feat/authelia` con 6 criterios de review; S2 post-merge por ese lane con el humano.
