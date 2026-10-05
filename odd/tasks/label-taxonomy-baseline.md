# ODD Baseline: label taxonomy v4 — closed world (every key gets a status)

**Route:** gentle-orchestrator in a dedicated worktree (branch `refine/label-taxonomy`, base = current `main` HEAD at launch). Parallel-safe with `refine/victoriametrics` (different files: taxonomy guide + namespace labels + rogue-key migrations; NO scrape selectors, NO VMUser — those belong to `odd/tasks/observability-scrape-label-standardization.md`. If both touch `apps/observability/ntfy/base/namespace.yaml` or linkding labels, the later merge wins by re-running the verifier).
**Authorized by:** user 2026-10-05 (gap scout: consumers-vs-keys joined repo-wide; several taxonomy keys have zero consumers, several live keys have no taxonomy entry).
**Launch gate:** L1→L4 baseline recorded; proceed when touched overlays build green + zero NEW failures vs baseline (same scoped-gate doctrine as the scrape-label task — absolute green is not required on a known-red base).
**TDD:** disabled (labels + docs). Verification = join commands below + new verifier, not tests.
**Delivery strategy:** 3 work-unit commits (A retire rogue keys, B namespace labels incl. headscale, C taxonomy v4 + verifier). Conventional commits only, no attribution.
**Scope constraint:** taxonomy statuses + namespace/object relabeling + verifier ONLY. Explicitly OUT: backup system design (pending standalone decision — keys marked reserved, never wired), alertmanager regrouping on criticality (verdict only: demote), Headscale deployment + its 5 rationale decisions (separate ADR-064 track; this task only guarantees headscale namespace carries the mandatory zone label), secret reads (names only, never values). AGENTS.md + opencode.json untouched.
**Reference:** gap scout 2026-10-05 (consumers table, dead keys, missing keys a–d, headscale minimal set); `docs/guides/labels-taxonomy.md` v3.3; namespace-contract skill + `docs/guides/namespace-label-contract.md`; ADR-061 (long/short precedent), ADR-063 (scrape lanes — do NOT re-litigate here).

## Step 0 — verify inputs (do NOT skip)

1. Consumer baseline reproduces scout:
   `rg -ln "athanor.io/network-zone" --glob '*.yaml' apps/ infrastructure/ clusters/ | wc -l` (expected ~20 files);
   `rg -rn "athanor.io/criticality" --glob '*.yaml' -l | xargs rg -L "matchLabels|matchExpressions|allowedRoutes|group_by" 2>/dev/null` (expected: every setter lacks a reader — write-only confirmed).
2. Rogue keys still live: `rg -n "athanor.io/scrape[^_-]" --glob '*.yaml' apps/ infrastructure/` (expected: linkding helm-release only);
   `rg -n "metrics.athanor.local/agent" --glob '*.yaml' apps/ infrastructure/` (expected: linkding scrape-service only).
3. Headscale namespace still bare: `rg -n "athanor.io/" apps/headscale/base/namespace.yaml` (expected: zero hits — only pod-security labels).
4. Known-good anchors (do not modify, ground truth for what "consumed" looks like):
   - `ccnp-rustfs-s3-access.yaml:12,41-42` (s3-client + requires-s3 ANDed, both directions)
   - `gateway-external.yaml:27,38` (gateway external selector)
   - `l2-announcement-policy.yaml:9` + `ip-pool-lan.yaml:12` (l2-announced serviceSelector)

If step 0 shows keys already retired upstream, STOP and report which ones instead of re-editing.

## A — retire rogue keys (migrate, never orphan)

1. `apps/linkding/base/helm-release.yaml:67` `athanor.io/scrape: "true"` → migrate to the kind lane (`scrape-target: service` on its scrape object; coordinate with refine/victoriametrics if that worktree already touched it — verifier decides, not pride).
2. `apps/linkding/base/observability/scrape-service.yaml:7` `metrics.athanor.local/agent` → drop (retired per ADR-063 §3).
3. `apps/linkding/base/observability/probe.yaml:8` rogue `scrape-target: probe` → drop (no kind-lane label on probe metadata).
4. Commit: `fix(labels): retire rogue scrape keys on linkding`.

## B — namespace labels: mandatory zone everywhere + headscale gap

1. Add `athanor.io/network-zone` to every `namespace.yaml` missing it — headscale-system FIRST (blocks its deployment; value per contract enum; if torn between `infra` vs `observability`, flag to user instead of guessing — the victoriametrics `infra`-vs-`observability` inconsistency is a known open wound, do NOT "fix" it by renaming here).
2. Do NOT add `gateway`/`metrics-scrape`/`scrape-target` speculatively: per headscale minimal set, those attach only when their consumer (route, gated scrape, probe) lands.
3. Add `athanor.io/backup-policy` to NO new workload (key has zero readers — reserved pending the standalone backup decision; setting it now would be cargo cult).
4. Commit: `fix(labels): close mandatory network-zone gaps incl. headscale-system`.

## C — taxonomy v4: closed world + verifier

Rewrite `docs/guides/labels-taxonomy.md` → v4.4 with a Status column; every key gets exactly one status:

| Status | Meaning | Keys (scout verdict) |
|---|---|---|
| `enforced-policy` | A selector consumes it; verifier fails if orphaned | `scrape-target`, `probe` (post-flip), `rule`, `s3-client` + `requires-s3`, `gateway: external`, `l2-announced`, `network-zone`, `app.kubernetes.io/name` |
| `metadata-only` | Set by convention, never selected; explicitly NOT a selector input | `owner`, `environment`, `component`, `part-of`, `instance`, `managed-by`, `role` (self-only — document as identity, not peer input) |
| `reserved-pending` | Exists for a decided-future system, zero readers today, MUST NOT be wired ad-hoc | `backup-policy`, `velero-backup`, `rustfs-backup` (pending backup decision); `log-format` (pending Loki); `gateway: internal` value (Gateway ignores it today) |
| `retired` | Must not appear; verifier fails on any hit | `scrape`, `metrics.athanor.local/agent`, `scrape-target: probe` value, `domain/layer/tier/delivery-method/docs-reference` (unless a consumer is produced — then promote, never silently use) |

Then `scripts/check-label-taxonomy.sh` (mirror `check-adr.sh` style): (1) every `athanor.io/*` + `metrics.athanor.local/*` key set anywhere must have a v4 row; (2) every `enforced-policy` key must have ≥1 consumer; (3) every `retired` key must have zero hits; (4) every namespace.yaml must carry `network-zone`.
5. Commit: `docs(labels): taxonomy v4 closed world plus verifier`.

## Acceptance criteria

- `scripts/check-label-taxonomy.sh` PASS (closed world holds).
- `scripts/check-scrape-labels.sh` (from the sibling track, if landed) still PASS — cross-verify, no turf war.
- `scripts/check-adr.sh` still PASS 6/6+.
- Touched overlays build green (kustomize + kubeconform); zero NEW L2 failures vs recorded baseline.
- 3 work-unit commits with the messages above.
- Follow-ups (NOT this task): backup standardization (unblocks `reserved-pending` keys); criticality regrouping IF anyone wants to promote it (default: stays metadata); ADR-064 Headscale decisions (consumes the `network-zone` + exposure verdicts from here).
