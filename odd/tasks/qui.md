# qui — modern qBittorrent UI (ODD deployment plan)

Status: Active. Base: `forgejo/main@6b662566` (includes #388 prowlarr-merged). Worktree: `~/workspaces/homelab.feat-qui`.
Objective: deploy qui as the human UI for qBittorrent; *arr apps keep pointing at qbit direct; OIDC bind deferred to post-SSO.

## Specs

- S1 (vehicle, user verbatim): "acordate, 'non helm-chart native == bjw-s/app-template', supongo que aplica a qui" → YES: upstream ships no chart (Docker only), so app-template 5.3.0 on the shared OCI pin (`oci://ghcr.io/bjw-s-labs/helm/app-template`), chartless path per ADR-113. No chart source, no mirror entry.
- S2 (image): `ghcr.io/autobrr/qui`, tag `v1.35.0` (latest stable 2026-11-01) + digest resolved via crane at authoring time (amd64+arm64; upstream documents tags only, digest is our pinning rule). Base alpine:3.23, runs as container; set `QUI__DISABLE_SELF_UPDATE=true`.
- S3 (namespace): `qbittorrent` (co-located with qbit). Hard reason: Local Filesystem Access requires mounting qbit's paths at IDENTICAL paths — a PVC cannot cross namespaces, so `media` placement would permanently drop LFA (folder cleanup, leftover deletion, cross-seed file ops). Reversible in one move if qbit ever migrates to `media` (qui moves in the same PR). Verify `media` ns exists in base at implementation; it does not change this decision.
- S4 (runtime): port 7476 (`QUI__PORT`); `/config` 1Gi `longhorn-strict-local` + `resource-policy: keep` + `recurring-job-group.longhorn.io/qui: enabled` (daily snapshot + weekly S3, mold linkding); `strategy: Recreate` (sqlite WAL, single writer); probes liveness `/healthz/liveness` + readiness `/healthz/readiness` on 7476 (all three health paths return 200 unconditionally — semantic paths anyway); env `PUID/PGID 568`, `UMASK 002`, `TZ America/Argentina_Buenos_Aires` (house identity); conservative requests/limits (100m/256Mi req, 1CPU/1Gi lim), tuned from VictoriaMetrics after a week.
- S5 (auth now): built-in Forms (single-user table) + ESO secret; NEVER `QUI__AUTH_DISABLED` (upstream requires an explicit bad-idea acknowledgement flag; house agents must not write it). `sessionSecret` from ESO, STABLE — rotation breaks decryption of stored qbit instance passwords (documented re-entry cost). `QUI__ALLOWED_HOSTS: qui.athanor.local` (checks received Host, ignores X-Forwarded-Host).
- S6 (auth later): OIDC-ready, NOT OIDC-now — `QUI__OIDC_ENABLED` + generic issuer/clientId/clientSecret vs the SSO IdP, bound in SSO-T6 after the Authelia pilot. qui is the first arr UI that speaks OIDC natively; no forward-auth needed for it.
- S7 (*arr wiring): Sonarr/Radarr/autobrr keep pointing at qbit DIRECT, not at qui's `/proxy/:key` endpoint. Reason: upstream states no preference, but documents semantic divergences (filtered `torrents/info`, empty-selector behavior) + a real API-key proxy regression history (PR #1948). Credential-hiding (the proxy's main value) is already covered by ESO. Revisit with evidence if qui-proxy proves itself; one-line change per client.
- S8 (backup model): COMPLEMENT, not replacement — qui native snapshots (`<dataDir>/backups`, JSON manifest + torrent blobs) cover qbit instance state; Longhorn RecurringJobs cover ALL of `/config` incl. `qui.db` + `config.toml` (which must restore TOGETHER — sessionSecret decrypts the DB). qui's own DB copies only valid while stopped (WAL/SHM included).
- S9 (networking): internal-only HTTPRoute `qui.athanor.local` → internal-gateway (mold linkding) + ReferenceGrant (gateway kube-system → Service) + CNP ingress from `cilium-envoy` to 7476 + egress 443 world (tracker icons + peer logos download at runtime). Metrics port 9074 stays OFF (unauthenticated by default — upstream warning) until basic-auth is configured.
- S10 (merge position): INDEPENDENT of prowlarr/radarr (talks to live qbit API only); may run parallel to SSO lanes (disjoint surfaces); merge AFTER the SSO pilot only if timing allows (else Forms now + OIDC edit later — cost: one line).

## Tasks

- [ ] T1 — HelmRelease + Service + probes + env + resources (S1,S2,S4). Route: delegated writer (new files only). Checks: helm template vs app-template schema clean, L1-L3 green, values-subset GATE.
- [ ] T2 — Storage: `/config` PVC + RecurringJobs daily/weekly (S4,S8). Route: same writer as T1 (one behavior). Checks: PVC bound `longhorn-strict-local`, jobs in `longhorn-system`, group label on PVC.
- [ ] T3 — Secret: ESO ExternalSecret (qui login + sessionSecret) + contract proposal for human to apply (S5). Route: inline proposal + one manifest. Checks: contract-audit remark satisfied (`remoteRef.key` == contract path); NO values in repo.
- [ ] T4 — Networking: internal HTTPRoute + ReferenceGrant + CNP (S9). Route: same writer as T1. Checks: 200 with auth / 401-302 without; route INTERNAL only (no external-gateway parent).
- [ ] T5 — First-run + restore drill (S5,S8): human creates account via internal route once (2 min, documented); drill Longhorn restore of `/config` in k3d. Checks: drill timings in Log; login + instance creds survive restore.
- [ ] T6 — OIDC bind (S6): DEFERRED to post-SSO-pilot; config keys recorded here, executed in SSO-T6. Checks: single SSO session covers Grafana + qui.
- [ ] T7 — Docs + close: workload notes, vocabulary if coined, fresh-session review, merge. Checks: T8 gates, review checklist.

## Log

- L1 (user verbatim): "hace el analisis necesario para todo el ODD plan deplyoment de qui ahora, tira scouters si es necesario, yo voy y me encargo de autelia en otra sesion, olvidate de authelia. Necesito asegurar que el ODD de qui ya esta ready y listo para deployed. acordate, 'non helm-chart native == bjw-s/app-template', supongo que aplica a qui"
- L2: scouts run 2026-11-11 — in-repo census (qbittorrent shape, app-template 5.3.0 pin, molds: route/linkding, ReferenceGrant, CNP-envoy, RecurringJob, ESO, reloader; contract blocked→human proposal; checks inventory) + upstream qui research (v1.35.0, /config contents, QUI__* env incl. OIDC + ALLOWED_HOSTS + BACKUP_DIR, /healthz paths unconditional-200, single-user table, proxy semantics + divergences, backup complement model, no sizing/replica docs, anti-patterns). Residual: digest unresolved (crane at authoring), CRD-drift n/a here.
- L3: base moved — #388 (prowlarr L2) merged into `forgejo/main`; qui independent of it. SSO owned by sibling session (`feat/sso-authelia`); this lane holds NO Authelia state by user order.
- L4: namespace decision S3 recorded with hard LFA reason; single reversible line. *arr→qbit-direct S7 recorded with divergence evidence; revisit needs proof, not opinion.
