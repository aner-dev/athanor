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

- [x] T1 — HelmRelease + Service + probes + env + resources (S1,S2,S4). Route: delegated writer (new files only). Checks: helm template vs app-template schema clean, L1-L3 green, values-subset GATE. **DONE** `a99b857f` — `helm template` vs `oci://ghcr.io/bjw-s-labs/helm/app-template:5.3.0` exit 0 (renders Deployment/Service/PVC/ServiceAccount; chart digest `sha256:0e13b1…` matches the repo pin), L1 pass, kustomize 10/10 PASS, kubeconform 34 resources valid, values-subset OK, label/namespace gates OK.
- [x] T2 — Storage: `/config` PVC + RecurringJobs daily/weekly (S4,S8). Route: same writer as T1 (one behavior). Checks: PVC bound `longhorn-strict-local`, jobs in `longhorn-system`, group label on PVC. **DONE** `a99b857f` (authoring; binding + job registration are live checks, see T5). Rendered PVC carries `storageClassName: longhorn-strict-local`, `helm.sh/resource-policy: keep`, `recurring-job-group.longhorn.io/qui: enabled`; both RecurringJobs render in `longhorn-system` via the production pin-escape.
- [x] T3 — Secret: ESO ExternalSecret (qui login + sessionSecret) + contract proposal for human to apply (S5). Route: inline proposal + one manifest. Checks: contract-audit remark satisfied (`remoteRef.key` == contract path); NO values in repo. **DONE for the manifest** `a99b857f`; the CONTRACT ENTRY IS THE OPEN BLOCKER — `scripts/validate-secrets-contract.sh` → `ERROR unknown-manifest: qbittorrent/qui-secrets` (GATE red until applied). Proposal in L7.
- [x] T4 — Networking: internal HTTPRoute + ReferenceGrant + CNP (S9). Route: same writer as T1. Checks: 200 with auth / 401-302 without; route INTERNAL only (no external-gateway parent). **DONE for authoring** `a99b857f`; internal-only verified by review (single `parentRefs` = internal-gateway/websecure), the 200/401-by-effect check needs a live reconcile (T5).
- [ ] T5 — First-run + restore drill (S5,S8): human creates account via internal route once (2 min, documented); drill Longhorn restore of `/config` in k3d. Checks: drill timings in Log; login + instance creds survive restore. **BLOCKED** waiting on: live reconcile of `feat/qui` (post-merge single-writer rule) + the human's 2-minute account creation in the UI.
- [ ] T6 — OIDC bind (S6): DEFERRED to post-SSO-pilot; config keys recorded here, executed in SSO-T6. Checks: single SSO session covers Grafana + qui. **DEFERRED by S6** (keys recorded verbatim in L8).
- [ ] T7 — Docs + close: workload notes, vocabulary if coined, fresh-session review, merge. Checks: T8 gates, review checklist. **PARTIAL** `a99b857f` shipped `apps/qui/base/README.md` (workload notes + first-run + restore notes); no new vocabulary coined. Open: fresh-session review + merge.

## Log

- L1 (user verbatim): "hace el analisis necesario para todo el ODD plan deplyoment de qui ahora, tira scouters si es necesario, yo voy y me encargo de autelia en otra sesion, olvidate de authelia. Necesito asegurar que el ODD de qui ya esta ready y listo para deployed. acordate, 'non helm-chart native == bjw-s/app-template', supongo que aplica a qui"
- L2: scouts run 2026-11-11 — in-repo census (qbittorrent shape, app-template 5.3.0 pin, molds: route/linkding, ReferenceGrant, CNP-envoy, RecurringJob, ESO, reloader; contract blocked→human proposal; checks inventory) + upstream qui research (v1.35.0, /config contents, QUI__* env incl. OIDC + ALLOWED_HOSTS + BACKUP_DIR, /healthz paths unconditional-200, single-user table, proxy semantics + divergences, backup complement model, no sizing/replica docs, anti-patterns). Residual: digest unresolved (crane at authoring), CRD-drift n/a here.
- L3: base moved — #388 (prowlarr L2) merged into `forgejo/main`; qui independent of it. SSO owned by sibling session (`feat/sso-authelia`); this lane holds NO Authelia state by user order.
- L4: namespace decision S3 recorded with hard LFA reason; single reversible line. *arr→qbit-direct S7 recorded with divergence evidence; revisit needs proof, not opinion.
- L5 (implementation, 2026-11-11): branch `feat/qui`, base `6b662566`, 2 commits ahead / 0 behind `forgejo/main`. Work unit `a99b857f` = 561 insertions / 6 deletions across 15 files. Delivery strategy: **single-pr** (one coherent app deploy, one feature branch; no chain). Route: direct inline for authoring after one `gentle-ai-explore` mold census (evidence budget fired: 4 lookups / 23k bytes before the writer). Digest resolved by crane: `sha256:a5b2f5faf6388cce257137c88e4b189458fd799cf9119ed476c980e5a69341b2`. NOTE for future measurements: the slice notice reported "5482 authored lines in 80 commits" — that is the stale local `main` (`5cdbcaff`) artifact of ADR-087, not this feature; `git rev-list --count forgejo/main..HEAD` = 2.
- L6 (decisions taken during authoring, each with the evidence that forced it):
  (a) **probes are exec-on-loopback, not httpGet** — upstream documents that `allowedHosts` validates the received `Host` and exempts health requests only when "the immediate connection peer is a loopback address"; a kubelet httpGet arrives from the node IP with `Host` = pod IP → `400` → pod never Ready. Same documented paths (`/healthz/liveness`, `/healthz/readiness`), `curl` proven present in the image (`crane export`).
  (b) **`QUI__SESSION_COOKIE_SECURE=true` added** (not in S4/S5 literally): the internal gateway terminates TLS on `websecure`, so a non-secure session cookie is a downgrade on the only route that exists.
  (c) **reciprocal qBit CNP lane added** (`apps/qbittorrent/base/networking/cnp.yaml`): qBit's policy had `ingress: []`, and Cilium admits a connection only when both ends allow it — without `qui → 8080` every qui API call would be denied. Coupled behavior, same commit.
  (d) **no login password projected through ESO** (T3 said "qui login + sessionSecret"): qui keeps one user as a password HASH in `qui.db`; projecting the plaintext as well would give the same credential a second home with no consumer reading it. Account creation stays the T5 UI step; the human keeps it in KeePassXC.
  (e) **`/data` (LFA) mount deliberately deferred**: mounting `qbittorrent-data` at identical paths grants qui write/delete reach over the media volume — a separate authorization, one edit when decided. This is why S3's namespace choice pays off later rather than now.
- L7 (CONTRACT PROPOSAL — human applies; `secrets/contract.yaml` is harness-blocked for agent read AND grep, so anchors are for you to confirm):
  File: `secrets/contract.yaml`. Anchor: alphabetical app section, insert after the `qbittorrent` section (confirm with `rg -n 'path: k8s/' secrets/contract.yaml`). Exact block:
  ```yaml
      # --- qui -------------------------------------------------------------
      - namespace: qbittorrent
        path: k8s/qbittorrent/qui
        responsibility: auth
        target:
          secretName: qui-secrets
          keys:
            session_secret: SESSION_SECRET
        properties:
          - name: session_secret
            generator: random:b64-32
            rotationClass: none
            rotationOwner: none
        consumers:
          - HelmRelease qui (QUI__SESSION_SECRET)
        notes: >-
          Forms-auth session secret; encrypts stored qBit instance passwords,
          so rotation forces re-entering every instance credential in the UI.
          NEVER rotate (rotationClass none on purpose). Generated once at
          converge (>=32 chars), then static.
  ```
  Why: `apps/qui/base/security/external-secret.yaml` references key `k8s/qbittorrent/qui` property `session_secret` (refs only); the contract has no `qui` entry → payload-contract gate: `ERROR unknown-manifest: qbittorrent/qui-secrets`.
  Apply: insert block → `mise run bao:converge` → `bash scripts/validate-secrets-contract.sh` (expect 0 errors) → after reconcile `kubectl -n qbittorrent get externalsecret qui-secrets` shows SecretSynced.
  Risk: item 1 (creates a stored secret that must never be rotated).
- L8 (OIDC keys for SSO-T6, recorded verbatim, NOT enabled): `QUI__OIDC_ENABLED`, `QUI__OIDC_ISSUER`, `QUI__OIDC_CLIENT_ID`, `QUI__OIDC_CLIENT_SECRET` (or `_FILE`), `QUI__OIDC_REDIRECT_URL` (= `https://qui.athanor.local/api/auth/oidc/callback`), `QUI__OIDC_DISABLE_BUILT_IN_LOGIN`. upstream: `oidcEnabled` cannot be combined with auth-disabled mode.
- L9 (gate evidence at close, 2026-11-11): `helm template` (5.3.0) exit 0; `validate-kustomize.sh apps/qui apps/qbittorrent` → 10/10 PASS; `validate-kubeconform.sh` → 34 resources valid / 0 invalid; `validate-yaml.sh` → pass (signal); `check-values-subset.sh` → OK (11 HelmReleases); `check-namespaces.sh` → PASS (33 namespaces); `check-label-taxonomy.sh` → **1 FAIL, pre-existing**: `athanor.io/config` has no row, first hit `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml:10` — a file this feature does not touch; `validate-secrets-contract.sh` → **FAIL, expected**: the L7 contract entry is not applied yet.
