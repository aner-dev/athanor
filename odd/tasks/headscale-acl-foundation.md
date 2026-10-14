# ODD: Headscale ACL foundation (database mode + minimal policy)

**Route:** direct-inline (single manifest file + task doc; writer trigger NOT fired).
**Authorized by:** user 2026-10-14 ("fundacional para implementar ahora"), gated on live operator version — gate PASSED (v0.6.1 live, chart 0.5.1, CRDs present).
**Launch gate:** scoped-gate — touched overlays build green + zero NEW failures vs baseline.
**TDD:** disabled (manifests). Verification = static builds + HuJSON validity + post-reconcile live proof (user shell or agent shell with kubeconfig — cluster reads allowed, mutations via GitOps only).
**Delivery strategy:** single work-unit commit. Conventional commit, no attribution, no push. NOTE: local commit does NOT activate anything — Flux reconciles from git remote; activation = merge/PR + Flux pull. State this in the close-out.
**Scope constraint:** `apps/headscale/base/headscale-server.yaml` (policy.mode + acl_policy) + README ACL note ONLY. Explicitly OUT: OIDC/groups-from-IdP (no issuer — users by `username@`), Tailscale SSH `ssh:` rules (deferred per PAM decision), exit-node grants (no exit node exists), AutoApprover objects (no tagged fleet yet), secret values.
**Reference:** operator v0.6.1 `ACLPolicyConfig` (tagOwners map + inline base, merged, pushed via SetPolicy; REQUIRES `config.policy.mode=database`); upstream policy docs (grants/acls, default-deny once defined, `autogroup:*`, `tagOwners`, trailing-`@` user refs); ADR-064 §3 (pre-auth stands), PAM verdict (no ssh: rules now).

## Step 0 — verify inputs (do NOT skip)

1. Live operator version (DONE 2026-10-14, agent shell): controller-manager `v0.6.1`, HR Ready True, 4 headscale CRDs present.
2. Live nodes census (read-only): `kubectl exec sts/headscale-sample -c headscale -- headscale nodes list` — record count before flipping (default-deny must not surprise).
3. No policy block in manifests: `rg -n "policy" apps/headscale/` (expected: only comments/docs — current model is allow-all by absence).

## A — database mode + minimal policy in Headscale CR

1. Add to `spec.config`: `policy: {mode: database}` (strict key — headscale validates at boot; schemaless passthrough means typos fail at runtime, so double-read).
2. Add `spec.acl_policy`:
   - `tag_owners: {"tag:server": ["group:admins"]}`
   - `inline:` strict-JSON (NO comments/trailing commas — must pass `jq empty`) policy:
     - `groups: {"group:admins": ["anerleon@"]}`
     - `acls`: admin→all accept; `anerleon@`→`tag:server:22` accept; personal→`tag:server:4533,8096` accept. Everything else default-deny.
3. Validate: `kustomize build` base+production green; extract inline JSON and `jq empty` it; kubeconform skips-only; kube-linter zero NEW vs stash-baseline; `check-adr.sh` PASS.

## B — README ACL note + commit

1. README: current model (allow-all by absence) → database least-privilege, family/tag extension points, exit/ssh deferred pointers.
2. Commit: `feat(headscale): enforce least-privilege ACL via database policy`. NO push. Close-out states activation path (merge → Flux reconcile → live proof).

## Acceptance criteria

- Static gates green + inline JSON jq-valid.
- Post-reconcile live proof (user or agent shell): `headscale nodes list` shows pre-existing nodes intact; login/enroll still works (fresh pre-auth key); `tailscale status` / subnet access matches policy (admin full, media ports reachable).
- Rollback documented: remove `acl_policy` + flip `policy.mode` back (or delete key) → allow-all restored; kubectl/exec recovery never depends on tailnet.
- Follow-ups (NOT here): family identity + groups, `ssh:` rules (needs IdP for check-mode value), exit-node grants (no exit node), AutoApprover (needs tagged fleet), Grafana/Loki.

## Progress

- [x] Step 0.1 operator gate passed (agent shell, 2026-10-14)
- [x] Step 0.2 nodes census (ZERO nodes, 1 user `anerleon` — zero lockout risk) + 0.3 no-policy confirm (rg clean)
- [x] A implemented + validated (build base+prod green, inline jq-valid, mode database, linter zero NEW)
- [x] B committed (id recorded here)
