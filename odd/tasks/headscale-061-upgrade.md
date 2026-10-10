# ODD Upgrade: Headscale operator v0.6.1 (chart 0.5.1) reimplementation

**Route:** user-executed in the `feat/headscale` worktree, on top of tip `e7e36b6` (same branch continues — 0.4.0 never reconciled live, so there is no landed baseline to preserve; polishing 0.4.0 first would be double work).
**Authorized by:** user 2026-10-10 (read-only 0.6.1 analysis: CRDs, charts 0.4.0 vs 0.5.1, samples, `controller.go` — evidence under `/tmp` notes, mirrored to Engram topic `odd/headscale/tasks`).
**Supersedes (version aspects only):** `odd/tasks/headscale-deployment.md` pin `0.4.0 stays`. The two pending 0.4.0 fixes from review (dangling `sourceRef.kind: HelmRepository`, bare `manager_image: headscale-api-key`) are SUBSUMED by U1/U2 below — not dropped, not duplicated. Everything else in the 0.4.0 task (scope, gates, boundaries) still holds.
**Launch gate:** Step 0 reconciled (tip + clean tree match). Proceed work-unit by work-unit; each greens its gates before the next starts.
**TDD:** disabled (manifests). Verification = commands below + live-cluster proof where marked (L6 needs kubeconfig, never blind).
**Delivery strategy:** 3 work-unit commits on `feat/headscale` (messages below). Conventional commits only, no attribution, no push (publishing stays human-owned).
**Delegation mandate (user executes, scouts optional):** if subagents are used, coordinator writes ZERO edits before parallel scouts return file:line evidence (CRD shapes, chart templates, controller naming, sample diffs); scouts return evidence only, executor synthesizes. If executed directly, work U1→U3 inline in order and record the fallback here.
**Scope constraint:** operator rewire (chartRef + tag `0.5.1`) + CRD swap + server manifest revalidation (headscale `v0.28.0`→`v0.29.4` decision + per-key config check + drop `manager_image`) + ESO binding redesign decision + full gates + L6 proof ONLY. Explicitly OUT: OIDC integration, DERP/STUN UDP exposure + LB allocation (relay phase later), `HeadscaleAutoApprover`/`acl_policy` adoption (needs `policy.mode=database` — follow-up), `HeadscalePreAuthKey` migration (follow-up — enrollment works via current path), MagicDNS-vs-Blocky full reconciliation beyond `vpn.*`, secret values (names only, never print). AGENTS.md + opencode.json untouched.
**Reference:** version map — OCI tags are CHART versions (`0.5.1` max, no `0.6.1` tag exists); chart `0.4.0` = operator `v0.5.3`, chart `0.5.1` = operator `v0.6.1`. Upstream breaking: `feat!: use CR name for resources` (#72), `fix!: cascade-delete api-key secret` (#73). Pod labels verified stable: `{name: headscale, instance: <cr-name>, managed-by: headscale-operator}` (`controller.go:739`, `headscaleAppName="headscale"`).

## Step 0 — reconcile branch tip (do NOT skip)

1. Tip is `e7e36b6`, tree clean, `git rev-list --left-right --count 'forgejo/feat/headscale...HEAD'` is `0 0`. If any of this differs, STOP and report instead of building on a moved base.
2. Confirm pre-existing Step-0 facts from the 0.4.0 task still hold: `rg -n "yourdomain" apps/headscale/` (zero hits), namespace `headscale-system` carries `athanor.io/network-zone: infra`, zero `TCPRoute`/`UDPRoute`, zero `clusters/` entries for headscale.
3. Known-good anchors (do not modify): `tailscale-overlay: 100.64.0.0/10`, K3s `10.42.0.0/16`/`10.43.0.0/16`, gateway listeners 80/443 (+ pre-existing `:2222` SSH, untouched).

## U1 — operator rewire on chart 0.5.1 via chartRef

1. `helm-release.yaml`: replace old-style `chart.spec.sourceRef` with `chartRef: {kind: OCIRepository, name: headscale-operator, namespace: flux-system}` (cilium/flux-operator mold — unanimous repo convention; zero precedent for `sourceRef.kind: OCIRepository`). Drop the `version:` pin from the release (pin lives in the OCI tag now). Keep `install/upgrade.crds: CreateReplace` untouched (ADR-066 Class 1).
2. `repository-helm.yaml`: `ref.tag: 0.5.0` → `0.5.1` (= operator v0.6.1). Glance at chart `rbac.yaml` 0.4.0→0.5.1 (only templates file that differs; `values.yaml` is identical) — no action expected, record the glance.
3. Verify: `kustomize build` of operator base/production + `kubeconform` 0 invalid on touched paths (Flux/CRD schemas skipped offline, as before).
4. Commit: `feat(headscale): rewire operator on chart 0.5.1 via chartRef`.

## U2 — server manifest for operator v0.6.1

1. `headscale-server.yaml`: DELETE `manager_image: headscale-api-key` (bare value is used verbatim as the sidecar image → `ImagePullBackOff`; upstream removed it from samples in v0.6.1 #116; default `ghcr.io/.../apikey-manager:latest` applies). Keep explicit `secret_name: headscale-sample-api-key` (equals the `<cr-name>-api-key` default — still valid, schema unchanged).
2. Decide headscale `spec.version`: `v0.28.0` (current) vs `v0.29.4` (v0.6.1 sample). Ask-free default: bump to `v0.29.4` (operator and headscale ship tested together; staying splits the tested pair). Revalidate EVERY `config:` key against headscale v0.29.x at startup semantics — `config` is now schemaless passthrough (API accepts anything, headscale rejects at boot): `server_url`, `prefixes` v4+v6, `dns` (MagicDNS), `derp.server.enabled=true` + region 999 + `:3478` (still relay-phase-gated: no UDP route), `database.type: sqlite` (sample now sets explicit `sqlite.path` + `noise.private_key_path` — adopt if 0.29.x requires, else record why defaults suffice). New CEL guard holds for ours (`rotation_buffer 240h < expiration 2160h`).
3. `HeadscaleUser`: no change expected (schema same shape + optional `pictureURL`); keep dummy contact per ask-free default, never invent.
4. `service.yaml`: NO CHANGE expected (selector verified against v0.6.1 pod labels) — rebuild proves it; if pods disagree live, STOP (L6 evidence wins over static).
5. Verify: `kustomize build` headscale base/production + `kubeconform` 0 invalid + `kube-linter` (only the known transient `dangling-service` until Flux reconciles).
6. Commit: `feat(headscale): reimplement server manifest for operator v0.6.1`.

## U3 — ESO binding redesign + gates + L6 proof

1. Decide (record as task + memory decision, ADR-064 §3 addendum only if behavior changes): the operator owns the auto-managed secret lifecycle — sidecar creates it with NO ownerReference, operator deletes it on teardown (`controller.go:60-66,260-275`). ESO `creationPolicy: Owner` on the SAME secret fights rotation. Options: (a) keep `auto_manage: true`, drop ESO, fill Vault out-of-band (recommended — preserves rotation, matches upstream design); (b) `auto_manage: false` + ESO-managed static key (loses rotation — needs explicit rotation ceremony); (c) ESO on a separate secret (rejected — `secret_name` is THE secret; no second-secret wiring exists). Vault prerequisite stands regardless: `secret/data/k8s/headscale/headscale:api_key` must exist before ESO syncs (applies only if any ESO path survives).
2. Re-run ALL gates: `kustomize build` (4 overlays), `kubeconform`, `scripts/check-adr.sh`, label verifiers, `kube-linter`.
3. L6 live (needs kubeconfig, never blind): Flux reconcile → `kubectl get headscale,headscaleuser -A` → tailnet login vs `https://vpn.athanor.dedyn.io` → verify ESO sync + API auth per the chosen option. If the Service selector disagrees with live pods, STOP and report (static analysis loses to live evidence).
4. Commit: `feat(headscale): redesign ESO binding for auto-managed secret lifecycle`.

## Acceptance criteria

- `kustomize build` of headscale base/production + operator base/production succeeds; kubeconform 0 invalid on touched paths.
- `scripts/check-adr.sh` PASS; label verifiers PASS; kube-linter shows only the known transient `dangling-service`.
- Placeholders stay gone; zero `oidc:` block; zero L4 routes; no version beyond chart `0.5.1` / headscale per U2 decision.
- ESO decision recorded explicitly (task + memory) — not left implicit.
- 3 work-unit commits with the messages above, no attribution, unpushed.
- Follow-ups (NOT this task, require live cluster or later phases): `HeadscalePreAuthKey` migration (tags-only keys), `AutoApprover` + `acl_policy` (needs `policy.mode=database`), DERP relay phase (`:3478`/`:41641` + LB), OIDC when an issuer exists, MagicDNS-vs-Blocky full reconciliation, operator `:50443` gRPC CNP rule, VM self-probe proof.
