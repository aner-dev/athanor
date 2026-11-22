# Miniflux workload

Internal RSS/news aggregator on `miniflux/v2:2.3.5`. All manifests are rendered
by `base/`; `production/` is a passthrough. This branch also adopts the app into
the live tree through `apps/kustomization.yaml`; no live mutation happens
before the PR is reviewed and merged.

## Decision provenance

- [Landing verdicts](../../../docs/research/rss-reader-selection.md) §7 —
  internal-only exposure, CNPG database, metrics scrape, stdout logs.
- [Chart vehicle](../../../docs/research/rss-reader-selection.md) §12 — bjw-s
  app-template via the shared OCI pin; the community chart was rejected because
  it lacks a digest key, defers PostgreSQL to a Bitnami subchart, and has no
  first-class workload policy. No upstream values were copied, recording the
  ADR-113 exception.
- [Fetch transport](../../../docs/research/rss-reader-selection.md) §13 and
  [sidecar verdict](../../../docs/research/rss-reader-selection.md) §14 —
  HTTP CONNECT in front of the Go fetcher, Tor as an unproven future chain.
- [Tracker](../../../odd/tasks/miniflux.md) — S2/S3/S4/S5/S6 decisions as
  narrowed for this slice.

## Current shape

- Namespace `miniflux`: network zone `apps`, `gateway: internal`, PSS
  restricted enforce/warn. The namespace opts into the baseline metrics-scrape
  ingress gate with `athanor.io/metrics-scrape: "true"` and has no S3 capability
  label (Barman deferred).
- App release: shared app-template OCI pin, exact image tag, no community
  chart, no chart-rendered Cilium objects. `DATABASE_URL` references the CNPG
  generated secret `miniflux-db-app` key `uri`; no secret value is stored here.
- Database: CNPG `miniflux-db`, one instance on `longhorn-postgres` (5Gi +
  3Gi WAL), checksums on. No `initdb.secret` is declared; CNPG generates
  `miniflux-db-app` and the workload reads its `uri` key.
- Network: Gateway ingress on `:8080`; app egress only to the database on
  `:5432` and to `miniflux-gost:8888`. Both `HTTP_PROXY` and `HTTPS_PROXY`
  target that CONNECT listener, so Go sends http and https feed GETs through
  the proxy. The proxy policy admits only Miniflux pods inbound and world TCP
  80/443 outbound. No DNS lane is duplicated and no external-name peer rules
  are authored.
- Observability: `METRICS_COLLECTOR=1`, Service label
  `athanor.io/scrape-target: service`, `VMServiceScrape` on port `http` path
  `/metrics` every 30s. CNPG instances carry `athanor.io/scrape-target: pod`
  per ADR-051. Logs are stdout; no trace pipeline is wired.
  **No dashboard in this slice — reason:** there is no live traffic baseline
  yet, so a panel set would be speculation; add one after the first feed polls
  are measured.

## Deviations and deferred gates

1. **App-level OIDC is not wired.** The merged research anticipated
   `OAUTH2_PROVIDER=oidc` with `_FILE` secrets; this slice implements the
   edge-only variant: the HTTPRoute calls the Authelia ext-authz backend on
   `/api/authz/ext-authz/` with `accept`, `Cookie` and `X-Forwarded-Proto`
   allowed through. No OIDC client secret or ESO object is introduced, and no
   local-auth flag is flipped. The cross-namespace ReferenceGrant in
   `authelia` is parent-owned.
2. **Image digest gate.** Docker Hub returned 401 and GHCR returned 404 when
   the digest was queried, so no SHA was invented. The values carry the exact
   `PENDING_DIGEST` comment; verify the digest before merge.
3. **Barman/backup contract gate.** There is no `k8s/miniflux` payload in
   `contracts/contract.yaml`, so no backup stanza, no backup schedule, no S3
   namespace label and no S3 writer label are added. Adding that payload is a
   human-approved contract change; until then the database has no off-site
   backup.
4. **Tor / leak-proof gate.** `miniflux-gost` is HTTP CONNECT fail-closed by
   policy — the app has no world lane — but it is **not anonymous**: requests
   leave from the residential IP. No Tor daemon is deployed because no Tor
   image digest was verified. Remote DNS behavior, chain fail-closed behavior
   and a real leak check remain unproven until the disposable-cluster lane
   runs them.

## Residual verification items

- Confirm Miniflux serves `/metrics` on the same `:8080` listener used by the
  Service; if the release exposes a separate metrics listener, the scrape
  endpoint needs a second port in a follow-up.
- Static config now sets both `HTTP_PROXY` and `HTTPS_PROXY` to the gost
  listener and `tests/scripts/test-miniflux-fetch-and-scrape.sh` pins the
  proxy-only CNP shape. Live proof of CONNECT for HTTPS feeds and of the SSRF
  private-network deny is still deferred to a cluster with external egress.
- Confirm CNPG generated `miniflux-db-app` with a `uri` key after adoption;
  no secret value is stored in this directory.
