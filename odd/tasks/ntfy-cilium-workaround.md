# ODD: ntfy-cilium-workaround — TCP bypass for the Gateway L7 deny

**Route:** dedicated worktree `feat/ntfy-cilium-workaround`, base `forgejo/main`
at `a01ff94b` (already carries the ntfy CNP `ingress+world+host` hunk — the
F1 half, proven insufficient on Forgejo). Owns ONLY
`infrastructure/controllers/core/networking/cilium/base/networking/gateways/internal/gateway-internal.yaml`
(listener hunk), `apps/observability/ntfy/base/networking/**` (TCPRoute +
kustomization line + any CNP touch), `apps/observability/ntfy/base/security/certificate-*.yaml`
(only if ntfy needs a new wildcard cert to serve TLS itself),
`apps/observability/ntfy/base/helm-release.yaml` (only TLS/persistence mount
bits), `docs/conventions/gateway-tcp-workaround.md` (already drafted, review
only). Zero overlap with `ntfy-feat`/`ntfy-fix` (adopt/auth tracks own ntfy
internals; this track owns the Gateway lane only).

**Authorized by:** user 2026-10-24 ("crea la skill nueva y tambien el
componente"; "crealo" for this ODD in the fresh `feat/ntfy-cilium-workaround`
session). Implementation authorized in this worktree only.

**Launch gate:** base HEAD `a01ff94b` recorded at plan creation. This task
file is the branch's first commit (single-file, no push). `git status` clean
except the two pre-drafted inputs
(`.opencode/skills/cilium-gateway-workaround/`, `docs/conventions/gateway-tcp-workaround.md`)
already copied into this worktree — review them, do not re-author.

**TDD:** not applicable (declarative IaC, no unit runner). Verification =
`kubectl kustomize` + `kubeconform` + `kubectl apply --dry-run=server` per
touched kustomization (L1→L4), plus post-reconcile curl probes below. No
invented RED.

**Delivery strategy:** ask-on-risk (default). Forecast ~3 work-unit commits
(T0 evidence, T1 lane, T2 verify). Conventional commits only, no
attribution, no push/merge without explicit user order.

**Route declaration:** direct mode, inline. Task touches 2 areas
(gateway-internal + ntfy networking) — neither the mapping trigger (4+
files) nor the writer trigger fires, so no scouts. Record fallback openly
if delegation is unavailable.

**Delegation mandate:** NONE — direct mode per above.

**Scope constraint:** give ntfy a pure-L4 lane bypassing the broken Gateway
L7 path — NOTHING else. Explicitly OUT: touching the `:443` HTTPRoute
(stays registered, broken-harmless), widening any backend CNP beyond the
existing `a01ff94b` hunk, Cilium version bumps, runner/registry lanes,
`design-cilium-policy` edits (separate skill, deliberately not extended).

**Reference:** `odd/tasks/fix-gateway-403.md` (SSOT — F1-verdict, F2-vs-F3,
revert order), `.opencode/skills/cilium-gateway-workaround/SKILL.md` +
`references/gateway-tcp-bypass.md` (runtime contract + template),
`docs/conventions/gateway-tcp-workaround.md` (component standard),
`docs/guides/gateway-49297-world-workaround.md` (durable record). Upstream:
`cilium/cilium#49297` (open).

## Tasks

- [x] **T0 — Evidence (read-only, do NOT skip).**
  (Done 2026-10-24, commit `6a4e17b9`. Results: `:443` → `403 Access
  denied` + `server: envoy`; bogus host → `404`; port-forward `:8080` →
  `200`; `a01ff94b` hunk live but deny persists (F1-class, expected);
  lane port **9444** free — live Gateway ports 80/443/2222/9443, zero
  `9444` hits in repo or cluster. TLS knobs proven: `listen-https` +
  `key-file`/`cert-file` per upstream docs for pinned `v2.31.0`;
  cert via app-namespace wildcard `Certificate` (Forgejo precedent);
  mount via app-template `persistence type: secret` (forgejo-runner
  precedent, no `defaultMode`); `base-url` must carry `:9444`;
  `behind-proxy` kept as-is.)
  1. Reprove the deny on ntfy: `curl -ksS -D - https://ntfy.athanor.local/ -o /dev/null`
     → expect `403 Access denied`, `server: envoy`. Bogus host → `404`.
  2. Prove the backend healthy: `kubectl -n ntfy port-forward svc/ntfy 8080`
     + `curl localhost:8080/` → ntfy content (not 403).
  3. Confirm the base hunk: `a01ff94b` CNP rule 5 (`ingress+world+host` on
     `:8080`) present in git AND live; record that it does NOT clear the
     deny (F1-class, expected).
  4. Pick a free lane port: `grep -n "port:"` on `gateway-internal.yaml`
     (taken: 80, 443, 2222, 9443-forgejo). Propose the ntfy port (e.g.
     9444) and prove no collision (live Gateway + Service ports).
  5. Prove ntfy's TLS-serving knobs BEFORE writing manifests: how ntfy
     serves HTTPS itself (`listen-https` + cert/key file keys in
     `server.yaml` per upstream docs for the pinned `v2.31.0`), how the
     cert Secret reaches the pod (cert-manager `Certificate` in ns `ntfy`
     + mount via helm values/persistence, Forgejo F2 precedent), and what
     `behind-proxy`/`base-url` must become when the Gateway stops
     terminating TLS. If the knobs don't exist on this chart/image, STOP
     and report instead of inventing values.
  6. Commit evidence (no source edits).

- [x] **T1 — Lane (listener + TCPRoute + backend TLS).**
  (Done 2026-10-24, commit `70c5c68c`. `gateway-internal.yaml`: `ntfy-tls`
  TCP `:9444` hunk; new `route-tcp-ui.yaml` TCPRoute → `svc/ntfy:8443`
  (different port from `:8080`, no duplicate-Cluster risk) + kustomization
  line; CNP rule 6 for `:8443` (same entities as rule 5 — new port, not a
  widening); `server.yaml`: `listen-https :8443` + `key-file`/`cert-file`
  + `base-url https://ntfy.athanor.local:9444`, `behind-proxy` kept;
  `helm-release.yaml`: service `https: 8443` + `persistence server-tls`
  (`type: secret`, no `defaultMode` per forgejo-runner precedent);
  production `Certificate ntfy-server-wildcard` (no Service FQDN — TLS
  consumers dial only the external hostname) + kustomization entry;
  convention doc reviewed unchanged. Checks: kustomize base+prod+gateways
  green; kubeconform zero NEW findings (SOPS-strict + missing-CRD classes
  identical to baseline); server dry-run green on gateway/tcproute/cnp/
  certificate. Base integrity PASS vs `forgejo/main`; ADR checks PASS.
  Skill dir `.opencode/skills/cilium-gateway-workaround/` reviewed, NOT
  committed — outside this track's owned paths.)
  1. `gateway-internal.yaml`: add `- name: ntfy-tls / protocol: TCP /
     port: <chosen> / allowedRoutes.from: All` (Forgejo `forgejo-tls`
     hunk as golden; deliberately NOT `TLS`+Passthrough — that still
     traverses Envoy and RSTs post-ClientHello).
  2. New `apps/observability/ntfy/base/networking/route-tcp-ui.yaml`
     (`TCPRoute` → `sectionName: ntfy-tls`, backend `svc/ntfy:8080` —
     confirm Service name/port live, `fullnameOverride: ntfy`) + register
     in `base/networking/kustomization.yaml`.
  3. Backend TLS per T0 findings: app-namespace wildcard `Certificate`
     (if needed), mount + server.yaml keys, `base-url:
     "https://ntfy.athanor.local:<port>"` so generated links work.
  4. Checks: `kubectl kustomize` on `apps/observability/ntfy/base` and
     production + gateway kustomization green; `kubeconform`; targeted
     server dry-run. Commit as work unit.

- [ ] **T2 — Verify live (post-merge reconcile).**
  1. `flux reconcile` the owning layers (GitRepo webhook does not fire on
     merges — manual reconcile required, Forgejo precedent).
  2. Node-local AND LAN-device: `curl -k https://ntfy.athanor.local:<port>/`
     → ntfy UI (not 403). Control: `:443` still `403`, bogus host still
     `404` (L7 path untouched).
  3. Structural: CEC has no SNI/`tcp_proxy` chains for the lane (Forgejo
     F3 precedent); `internal-gateway` listener `Programmed/Accepted`
     true, `attachedRoutes: 1`.
  4. Layers 02 + 05 `Ready` at the new revision; blackbox probe + scrape
     unaffected (note any auth interaction with `deny-all` + `require-login`
     in the verdict, do not redesign auth here).

## Acceptance criteria

- Lane answers backend content on `:<port>` from node AND LAN; `:443`
  behavior unchanged (still `403` until upstream fixes it).
- Diff owns ONLY the paths in Route; no `:443` route edits, no CNP
  widening beyond `a01ff94b`, no version bumps.
- Skill + convention inputs reviewed (not blindly committed); SSOT
  `fix-gateway-403.md` updated with the ntfy lane state + revert pointer.

## Applicable checks

L1→L4 locally on touched kustomizations before any live apply; L6 never in
CI. Post-reconcile probes in T2 are the only live proof. `forgejo` is the
canonical remote for pushes/PRs; no pushes without explicit order.

## Post-merge (pending — PR #133)

- PR: https://forgejo.athanor.local:9443/forgejo_admin/athanor/pulls/133
  (open, no conflicts 2026-10-24). Merge is human; the GitRepo webhook does
  NOT fire on merges, so every step below is manual.
- [ ] Reconcile the owning layers at the merge revision:
  `flux reconcile source git flux-system && flux reconcile kustomization flux-system --with-source`,
  then `flux reconcile kustomization layer-02-controllers-core layer-05-apps`;
  both layers `Ready` at the new revision.
- [ ] Node-local AND LAN-device: `curl -k https://ntfy.athanor.local:9444/` →
  ntfy UI (not 403). Controls (L7 path untouched): `:443` still `403`,
  bogus host still `404`.
- [ ] Structural: CEC carries no SNI/`tcp_proxy` chains for the lane (Forgejo
  F3 precedent); `internal-gateway` listener `Programmed`/`Accepted` true,
  `attachedRoutes: 1`.
- [ ] Blackbox probe + scrape unaffected (note any auth interaction with
  `deny-all` + `require-login` in the verdict, do not redesign auth here).
- Close: tick each box with observed output lines here; mark T2 done above;
  update SSOT `odd/tasks/fix-gateway-403.md` NTFY-1 to verified-live (or record
  the failure). Grep contract: this header reads `## Post-merge (pending`
  until every box is ticked, then `(done YYYY-MM-DD)`.

## Log

- L1 (2026-10-24): user request verbatim — "crea la skill nueva y tambien el
  componente" + "Creaste el ODD? No lo veo ni tampoco en feta/ntfy. crealo
  y/o pasame el prompt para el planner en seison fresca de feat/ntfy".
  Pre-drafted inputs (skill + convention) authored in the sibling
  `feat/forgejo-token-broker` worktree, copied into this worktree before
  planning. Base already carries the ntfy CNP hunk `a01ff94b` (F1 half).
