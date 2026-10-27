# grafana-admin-secret — repair Grafana admin Secret projection (ESO/OpenBao K1 gap)

Pod `grafana-grafana-*` is `CreateContainerConfigError`: kubelet reports `secret "grafana-admin" not found` while the image is already present. The K3 `ExternalSecret` manifest is internally consistent; the K1 contract payload `k8s/grafana/grafana` was never declared (allowlisted `unknown-manifest`), so converge never created the record and ESO never synced the target Secret.

Branch `fix/grafana-admin-secret` from `forgejo/main` `2933c45a`. Delivery: `single-pr`. Test runner: none (declarative manifests; mechanical gates only).

## Specs

- **S1** The live failure is exactly: `Warning Failed 70s (x419 over 91m) kubelet spec.containers{grafana}: Error: secret "grafana-admin" not found` + `Error from server (BadRequest): container "grafana" in pod "grafana-grafana-76d46bbc5b-262ff" is waiting to start: CreateContainerConfigError` with image `docker.io/grafana/grafana:13.2.3-distroless` already present. Fixed = pod Running, no `CreateContainerConfigError`.
- **S2** "verificaste que el step del secret siga el estandar del secret management del cluster?" — the fix follows ADR-088 + `docs/conventions/external-secrets-contract.md` §11 exactly: contract entry first (path, properties, generator, rotation, target, keys), then `mise run bao:converge`, manifest already exists so verify reachability + `metadata.name == target.name`, then `mise run bao:audit --live` green **before merging**, allowlist removal as part of closing the gap.
- **S3** Secret discipline (non-negotiable): never print values; name the Secret, never dereference it (`-o yaml`, `custom-columns='...:.data'`, `jsonpath{.data}` all forbidden — §6 of the secret-management guide); verify by effect (`ExternalSecret` `Ready=True` / `SecretSynced`), never by reading the resulting Secret.
- **S4** G1 from `odd/tasks/grafana-token-followup.md`: `metrics-db-vmuser-grafana.yaml` reads `grafana-auth-token` and no ESO creator exists. In scope: create it or record explicit out-of-scope with reason. No new debt without a tracking entry.
- **S5** Chart/image skew is noted, not root cause: live image `13.2.3-distroless` vs chart `13.2.7` pinned in `repository-oci.yaml:13`. Reconcile (pin image or document drift), keep `VMUser` datasource wiring untouched.
- **S6** Gates before PR: `mise run bao:audit` 0 errors, `bao:audit --live` names-only green for `grafana/*`, L1→L4 on touched overlays, `scripts/check-base-integrity.sh --base forgejo/main --all`, no plaintext values in git. `Risk: item 2 (secrets/ExternalSecret/OpenBao refs)` — standard ceremony, no new write identity.

## Tasks

- T1 [ ] S1 — Fase-0 read-only evidence: `kubectl -n grafana get externalsecret grafana-admin` (conditions only) + `get secret` (existence/metadata only) + events + `bao:audit`/`--live` + `git log --oneline -10 -- apps/observability/grafana`. Route: inline. No cluster mutation.
- T2 [ ] S2,S3 — K1 payload for `k8s/grafana/grafana` (responsibility `admin`, target `grafana-admin`, properties `admin_username`/`admin_password` + generator/rotation per forgejo-admin precedent) → `bao:converge` → `audit --live` green → remove allowlist entry. Route: inline.
- T3 [ ] S4 — G1 `grafana-auth-token`: creator ExternalSecret + K1, or explicit out-of-scope with reason + tracking. Route: inline.
- T4 [ ] S5,S6 — Reconcile image skew, full gates, single PR against `forgejo` (`tea` PR, never `wt merge`). Route: inline.

## Log

- L1 (user, verbatim, 2026-10-26): "Hay que arreglar grafana, tira explore sub-agent y planeemos ODD para un worktree de fix thorough."
- L2 (user, verbatim, 2026-10-26): "verificaste que el step del secret siga el estandar del secret management del cluster? ya que lo cambiamos significativamente hace algunos dias en un worktree ya mergeado."
- L3 (decision, 2026-10-26): Loki deployment OFF — rationalize later, out of this feature. Harness micro-fix (AGENTS.md contradiction + bao-operator §11) routed to `refine/homelab-agentic-harness`, not here.
- L4 (evidence, 2026-10-26): scout map + spot-check confirmed H1 (record missing/allowlisted WARN, `bao:audit` 0 errors / 5 WARN incl `grafana/grafana-admin`); manifest `security/external-secret.yaml:1-22` clean; second gap G1 open; worktree created by agent `wt switch --create fix/grafana-admin-secret --base forgejo/main --no-cd`, HEAD `2933c45a`.
