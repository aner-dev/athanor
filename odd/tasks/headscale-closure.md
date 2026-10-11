# ODD Closeout: Headscale remaining gaps (feat/headscale)

**Route:** user-executed in the `feat/headscale` worktree (branch `feat/headscale`, tip `a38c7f6`, ahead 8 of `forgejo/feat/headscale` at plan time).
**Authorized by:** user 2026-10-11 (closeout plan for this worktree; small CNP fix included as a step).
**Supersedes (wiring aspect only):** `odd/tasks/headscale-deployment.md` step A.3 ("add Flux Kustomization for apps/headscale") — stale. Live evidence: `clusters/athanor/05-applications.yaml` reconciles `./apps` wholesale (`path: ./apps`), so no per-app `clusters/` entry is needed. The real wiring gate is `layer-04-configs` going green (its dangling refs live in the separate `layer-04-storage-refs` track), since `layer-05-apps` has `dependsOn: layer-04-configs`.
**Launch gate:** Step 0 reconciled (tip + tree state match). Proceed work-unit by work-unit.
**TDD:** disabled (manifests). Verification = commands below; no L6 needed except where marked (needs kubeconfig, never blind).
**Delivery strategy:** 2 work-unit commits on `feat/headscale` (messages below). Conventional commits only, no attribution, no push (publishing stays human-owned).
**Delegation mandate (coordinator synthesizes, scouts explore):** parallel scouts via `gentle-ai-explore` were attempted 2026-10-11 and failed (agent error); executed inline under fallback — coordinator records this here. If subagents are used for U1→U3, coordinator writes ZERO edits before parallel scouts return file:line evidence; scouts return evidence only, executor synthesizes.
**Scope constraint:** CNP cleanup + wiring proof + contact decision + `TODO.md` disposition + full gates ONLY. Explicitly OUT: deSEC integration (`desec-io-integration.md`, fresh worktree), layer-04 dangling refs (`layer-04-storage-refs.md`, fresh worktree from main), DERP/STUN relay phase, OIDC, `HeadscalePreAuthKey` migration, `AutoApprover`/`acl_policy`, MagicDNS-vs-Blocky full reconciliation, secret values (names only, never print). AGENTS.md + opencode.json untouched.
**Reference:** ADR-037 (prune per-workload port-53 blocks; global `ccnp-global-dns-egress` owns DNS) + ADR-061 (selector short/long forms); `odd/tasks/cilium-policy-refining.md:26` (atuin/ntfy DNS deletion precedent, linkding golden pattern); `odd/tasks/headscale-061-upgrade.md` (U1→U3 done, this plan closes the leftovers).

## Step 0 — reconcile tip (do NOT skip)

1. `git log --oneline -1` is `a38c7f6`; `git status --short` shows exactly `M TODO.md` + `?? odd/tasks/desec-io-integration.md` + `?? odd/tasks/layer-04-storage-refs.md` (the two untracked tasks belong to OTHER worktrees — never touch them here). If any of this differs, STOP and report.
2. Confirm anchors: `rg -n "yourdomain" apps/headscale/` zero hits; `apps/headscale/base/namespace.yaml` carries `athanor.io/network-zone: infra`; `clusters/athanor/05-applications.yaml` still `path: ./apps` with `dependsOn: layer-04-configs`.
3. Known-good versions (do not bump): operator chart `0.5.1` (= operator `v0.6.1`), headscale `v0.29.4`.

## U1 — CNP cleanup: drop DNS duplication + fix stale NOTE

1. `apps/headscale/base/networking/cnp.yaml`: DELETE the egress DNS block (`toEndpoints k8s-app: kube-dns`, ~lines 43-53) — already covered by `ccnp-global-dns-egress` (`ccnp-coredns.yaml:4-22`, `endpointSelector: {}`, `toServices kube-dns:53`). Follow the linkding golden pattern: no DNS block, one comment line `inherited via CCNP` (matches `cilium-policy-refining.md:26` precedent for atuin/ntfy).
2. Same file: fix the trailing `NOTE` claiming the operator `:50443` gRPC rule was "intentionally left out" — the rule EXISTS (ingress §3, added in `7032468`). Update the NOTE to state it is live-proven required, or delete it.
3. Verify: `kustomize build apps/headscale/base` + `kubeconform` 0 invalid on touched paths; selector check `rg '(?<!k8s:)io\.kubernetes\.pod\.namespace' --glob '*.yaml' apps/headscale/` zero hits (ADR-061:37).
4. Commit: `fix(headscale): drop duplicated DNS egress, correct CNP note`.

## U2 — wiring proof: no per-app entry, layer dependency green

1. Prove negative: `rg -l "headscale" clusters/` returns zero hits AND `rg -l "kind: Kustomization" clusters/` shows only layer manifests — record both outputs as evidence that no per-app entry is the correct state (deployment.md A.3 superseded, see header).
2. `kustomize build apps/headscale/base` + `apps/headscale/production` green; `kubeconform` 0 invalid; `scripts/check-adr.sh` PASS; label verifiers PASS; `kube-linter` no NEW findings vs U1 baseline (known transient `dangling-service` until Flux reconciles).
3. L6-lite (needs kubeconfig, never blind): after merge of BOTH this track and the layer-04 track, `flux get kustomization layer-04-configs layer-05-apps` both True. If layer-05 stays False for a different reason, report as a new finding — do not expand scope.
4. Commit: fold into U1 commit if trivially small, else `feat(headscale): prove layer-05 wiring with no per-app entry` — record the choice with reason.

## U3 — contact decision + TODO.md disposition + gates

1. `apps/headscale/base/headscale-user.yaml:8`: resolve the `email` field per the recorded user decision (default if undecided: KEEP the dummy `aner@athanor.internal` — headscale without OIDC never sends mail or verifies it, ADR-064 §3; do not invent PII). Options already briefed: (a) keep dummy, (b) `dev-aner@proton.me` (already public as commit author, zero new PII), (c) real-name address (rejected — irreversible PII in git for zero function), (d) tuta/disroot alias (rejected — weaker deliverability + new identity for zero function). Record the chosen option + reason in this file.
2. `TODO.md`: either commit the 4-line hubble-noise hunk or revert it — record the choice. It is future-cluster-noise, not a headscale gate; it must not ride silently uncommitted.
3. Full gates re-run: `kustomize build` (headscale base/production + operator base/production), `kubeconform`, `scripts/check-adr.sh`, label verifiers, `kube-linter`.
4. Commit: `docs(headscale): resolve contact identity and TODO disposition` (or fold — record choice).

## Acceptance criteria

- CNP DNS block gone; stale NOTE fixed; selector check zero hits.
- Wiring evidence recorded (zero `clusters/` hits + layer-05 `path: ./apps`); builds green; `check-adr.sh` PASS.
- Contact decision recorded explicitly (task file) — not left as dummy-by-inertia if a real address was chosen, not invented if undecided.
- `TODO.md` either committed or reverted — tree clean except the two foreign untracked task files (which stay untouched).
- ≤2 work-unit commits with the messages above, no attribution, unpushed.
- Follow-ups (NOT this task): deSEC track, layer-04 track, relay phase (`:3478`/`:41641` + LB), OIDC, PreAuthKey/AutoApprover, MagicDNS-vs-Blocky, tailnet login proof, VM self-probe.

## Execution record (2026-10-11, feat/headscale tip a38c7f6)

- U1 `366ca2f fix(headscale): drop duplicated DNS egress, correct CNP note`:
  DNS block deleted (ADR-037), WAN/API renumbered, stale NOTE corrected.
  Gates: kustomize build OK; kubeconform 10 valid / 0 invalid (4 CRD-kinds skipped
offline); selector check clean; kube-linter only known transient `dangling-service`.
- U2 wiring proof (no commit — verification only, nothing to fold): zero `clusters/`
  hits (layer manifests only), `05-applications.yaml` still `path: ./apps`,
  placeholders gone, zone label present; builds base/production + operator
  base/production green; check-adr.sh + label-taxonomy PASS. L6-lite: layer-04-configs
  Ready True live (dangling-refs premise not holding); layer-05-apps Ready FALSE for a
  NEW reason (duplicate Namespace forgejo id via apps/forgejo/production) — reported as
  new finding, scope NOT expanded (forgejo owner's lane).
- U3 contact decision: KEEP dummy `aner@athanor.internal` (recorded in
  apps/headscale/README.md `Functionality` section — email cosmetic without OIDC).
  TODO.md 4-line hunk committed here (owner-authored cluster noise; revert freely if
  unwanted) — tree left with only foreign untracked drafts + stale scaffolding copies
  (068/069, headplane README/skills) pending deletion at rebase time.
