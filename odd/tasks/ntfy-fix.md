# ODD: ntfy fix — labels, single deploy path, config wiring, ports, policy, auth

**Route:** dedicated worktree (branch `fix/ntfy`, base = current `main` HEAD at launch). Owns ONLY `apps/observability/ntfy/**`, `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-ntfy-alerts.yaml` (secretRef-only), `infrastructure/controllers/core/system/flux-operator/base/security/external-secret-ntfy.yaml` (only if referenced), `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml` (URL/auth-only). Zero overlap with `refine/cilium-policies` (that track owns CNP selector syntax; this track owns ntfy ports/egress content only — coordinate, don't duplicate).
**Authorized by:** user 2026-10-11 (read-only explore findings + "crealo" for ODD doc; implementation authorized in `fix/ntfy` worktree only, in this worktree stay read-only except this task file).
**Launch gate:** record `main` HEAD at launch; this task file committed single-file before worktree branches (ODD committed-base rule). L1→L4 green on touched kustomizations before any live apply; L6 never blind. `git status` clean except this task commit.
**TDD:** not applicable (declarative IaC, no unit runner). Verification = `kubectl kustomize`, `kubeconform`, `kubectl apply --dry-run=server` per touched kustomization + post-reconcile probe/scrape proof. No invented RED.
**Delivery strategy:** ~4 work-unit commits (A labels+deploy-path, B config+ports+service+route, C policy+persistence, D auth/consumers+hygiene). Conventional commits only, no attribution, no push (push/PR = user decision).
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (sibling app-template patterns, Gateway/HTTPRoute golden, RustFS S3 policy, observability contract), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** make ntfy deploy, serve, persist, and alert — NOTHING else. Explicitly OUT: Stalwart SMTP (stays commented), Twilio, Stripe/billing, web-push keys, iOS upstream relay, multi-node/HA, Cilium selector-syntax normalization (other track), flux-operator chart upgrade.
**Reference:** ADR-047 (buckets), ADR-061 (CNP short vs long), ADR-040 (prefix format), `docs/guides/observability-stack.md`, `docs/guides/testing-and-validation.md` L1→L6, sibling goldens `apps/atuin/base/helm-release.yaml` + `apps/linkding/base/helm-release.yaml` + their `route-http`/`cnp.yaml`.

## Step 0 — verify inputs (do NOT skip, all read-only)

1. `git log --oneline -3` on main; record HEAD. `git status --short` clean.
2. Re-prove each claim before fixing (STOP and report if any mismatches — plan stale):
   - `kubectl kustomize apps/observability/ntfy/base | rg "openbao"` → must still hit (proves label contamination from `base/kustomization.yaml`).
   - `python3 -c` parse of `base/deployment.yaml` → `spec.template.spec` is `None`, stray keys `containers,volumes` (proves broken indent).
   - `rg -n "ntfy-config" apps/observability/ntfy/` → two names (`ntfy-config` in helm values vs `ntfy-configmap` in deployment) + zero `configMapGenerator` (proves orphan config).
   - `rg -n "port|8080|4000|:80\b" apps/observability/ntfy/base/helm-release.yaml apps/observability/ntfy/base/server.yaml apps/observability/ntfy/base/networking/cnp.yaml infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml` → four-way mismatch (proves port chaos).
   - `ls apps/observability/ntfy/staging/` empty + `ls -l base/storage/backup-s3.yaml` 0 bytes (proves dead overlay/empty backup).

## A — Labels + single deploy path (load-bearing, first)

1. `base/kustomization.yaml`: replace the entire `labels:` block (currently `openbao/platform-security/openbao-production/vault`) with ntfy identity: `app.kubernetes.io/name: ntfy`, `app.kubernetes.io/part-of` per taxonomy (confirm sibling value, likely `observability`), drop `instance: openbao-production` + `role: vault` (or set the real ntfy role per taxonomy — verify, don't invent). Re-run `kubectl kustomize .../base | rg openbao` → must be zero.
2. Delete `base/deployment.yaml` (broken indent, stale `binwiederhier/ntfy:v2.11.0`, TODO already says app-template wins). Single deploy path = `helm-release.yaml` (`ghcr.io/0xerr0r/ntfy`, verify tag `v0.34.0` is current-intended, don't bump opportunistically).
3. Validate: `kubectl kustomize` base + production, `kubeconform`, `kubectl apply --dry-run=server`.
4. Commit: `fix(ntfy): correct labels and keep single app-template deploy path`.

## B — Config wiring + one port + Service + Gateway route

1. Decide single source of truth for listen port (recommend `8080` to match `server.yaml:listen-http`, else change server.yaml — either way exactly ONE port everywhere). Scout sibling `route-http` golden first (longhorn/openbao/blocky) for the Gateway pattern.
2. Wire `server.yaml` into the pod: add `configMapGenerator` (or equivalent app-template mechanism) producing the config the `persistence.config` block references; unify the name (`ntfy-config` vs `ntfy-configmap` — pick one); reconcile mount paths (`/app/config.yml` in helm values vs `template-dir: /etc/ntfy/templates` + `cache-file/auth-file` paths in server.yaml). Ntfy must actually read the shipped `server.yaml` (prove via rendered manifest, not assumption).
3. `helm-release.yaml:service`: drop `LoadBalancer` + `lbipam` IP + `dns-udp/dns-tcp:53` (blocky copy-paste). Replace with sibling-pattern `ClusterIP` + single `http` port = the chosen port. Keep `athanor.io/probe: blackbox` label (VMProbe depends on it).
4. Add missing Gateway route: new `base/networking/route-http.yaml` (+ wire into `base/networking/kustomization.yaml`) following the repo golden, hostname matching `base-url`. Either create the route or change `base-url` — never leave them disagreeing. `behind-proxy: true` stays (Gateway Envoy in front).
5. Probes in `helm-release.yaml` → same chosen port, path `/` (documented: no `/healthz`).
6. Validate L1→L4; commit: `fix(ntfy): wire server config and unify service ports with gateway route`.

## C — Policy + persistence (prove with Hubble, not assumptions)

1. `base/networking/cnp.yaml`: ingress `toPorts` must equal the chosen port (today bare `80` ×3 — stale). Keep endpointSelector `app.kubernetes.io/name: ntfy` (matches sibling pattern; do NOT touch selector syntax — other track owns it). Egress: keep `world:443` (WebPush/FCM) + ADD lane to `rustfs` namespace port `9000` for the S3 attachment endpoint + DNS (verify whether DNS inherited via CCNP like linkding golden; if yes, comment it, don't duplicate).
2. Persistence: mount the existing `ntfy-data-pvc` (or app-template PVC equivalent) at `/var/lib/ntfy` + `/var/cache/ntfy` so `auth-file`/`cache-file` survive restarts. `storage/kustomization.yaml` + helm `persistence:` must agree on ONE mechanism (no PVC mounted twice via two paths).
3. `storage/backup-s3.yaml` (0 bytes): either implement the Velero/backup stanza following a sibling golden or DELETE the file. No empty files shipped.
4. Validate + commit: `fix(ntfy): align network policy and persist data paths`.

## D — Auth/consumers + hygiene (alerts must survive deny-all)

1. Decide: either (a) wire auth into every consumer (Flux Provider `secretRef: ntfy-auth` un-commented + VMA webhook `authorization`/header + blackbox/VMScrape credentials or auth-exempt paths), or (b) document why anonymous `/`, `/metrics`, topic webhooks are safe behind Cilium policy + Gateway. With `auth-default-access: deny-all` + `require-login: true`, option (a) is expected — prove `/metrics` scrape + blackbox probe return 2xx post-change, else `NtfyDown`/`NtfyProbeFailed` fire forever.
2. `ntfy/base/security/external-secret.yaml` (`database_url/admin_password/base_url` → `ntfy-secrets-bundle`): either consume via `env`/volume in helm values or DELETE the unused keys. Same for flux-system `ntfy-auth` if Provider stays anonymous (don't ship secrets nothing reads — but check SOPS posture before deleting).
3. Hygiene: delete `server-reference.yml` (upstream defaults dump — link docs instead) OR move to `docs/` with version pin; resolve `staging/` (add kustomization or delete dir — no dead overlays); fix `server.yaml:attachment-cache-dir` placeholder creds (`<ACCESS_KEY>:<SECRET_KEY>`) to secret-ref pattern per SOPS posture, verify bucket `athanor-vault` per ADR-047.
4. Validate full L1→L4 + post-reconcile: `probe_success{job="blackbox-ntfy"}==1`, `up{job="ntfy"}==1`, test alert end-to-end (Flux test alert → topic).
5. Commit: `fix(ntfy): authenticate consumers and remove dead overlays`.

## Acceptance criteria

- `kubectl kustomize` base+production: zero `openbao`; `kubeconform` + server dry-run clean.
- ONE deploy path (helm only), ONE port (server=probes=service=CNP=receivers=route), config provably mounted (rendered manifest shows it).
- HTTPRoute exists and `base-url` matches it; CNP egress covers rustfs:9000; data paths mounted; no 0-byte YAML; no dead `staging/`.
- Post-reconcile: blackbox probe green, metrics scrape green, Flux→ntfy and vmalert→ntfy test notifications delivered.
- Diff owns ONLY the paths in Route; no SMTP/Twilio/push changes; Cilium syntax left to the other track.
