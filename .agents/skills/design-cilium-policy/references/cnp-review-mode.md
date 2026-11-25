# CNP review-mode protocol (ported)

> **Precedence.** `SKILL.md` wins over this file wherever they disagree, and the
> binding authority for any egress decision is `docs/adr/122-*.md` — not this
> file. The live counts and `file:line` anchors below are a **2026-11 snapshot**;
> re-measure before quoting them. Ported content is preserved as-is on purpose
> (no silent edits to another document's doctrine); stale statements are flagged,
> not rewritten.

Ported verbatim (T2/S4, `odd/tasks/skill-tree-consolidation.md`) from the retired
`.opencode/skills/design-cilium-policy/SKILL.md` Phase model, so no review-mode
doctrine is lost now that `.opencode/skills/` is retired (S15; `odd/tasks/retire-opencode-skills.md`)
(S3/S5). This file carries the sections that had NO counterpart here: the
mandatory cluster CCNP baseline read, the inline validation steps, and the whole
review mode with its severity ladder and L7/Envoy enforcement check.

Mapping, so the Phase numbering below reads correctly:

- Phase 0 / 0.5 (baseline) — here. The AUTHORING path in `SKILL.md` assumes the
  same baseline; the live-first discipline also appears in
  `workload-decision-review/SKILL.md:52`.
- Phase 1 (analysis) — substance lives in `references/analysis-checklist.md`.
- Phase 2 (authoring) — surface lives in `references/cnp-schema.md`.
- Phase 3 (validation) + Phase 4 (review) — here.

Where this file and `SKILL.md` disagree, `SKILL.md` wins: it carries the current
datapath and DNS-egress doctrine (ADR-081, ADR-086, ADR-122), and the ladder below
is a review taxonomy, not a second authoring standard. The Apache-2.0 attribution
of the severity ladder travels with the ladder (final section).

---

## Phase 0: Load cluster CCNP baseline (MANDATORY)

The agent MUST know the current cluster-wide policy state before designing any CNP.

**Primary source:** Run `kubectl get ccnp -A -o yaml` and read the output.

Summarize the active cluster-wide policies before proceeding. If this step is skipped, the resulting CNP may conflict with or duplicate existing CCNP rules.

## Phase 0.5: Missing baseline is a HARD STOP (CONDITIONAL — only if Phase 0 fails)

If `kubectl get ccnp -A -o yaml` fails (cluster unreachable, kubeconfig missing, RBAC denied), then:

1. Report the exact failure (command, exit status, stderr summary) and state that
   unverified cluster-wide policy state cannot be assumed safe to author against.
2. Ask the user for an explicit decision to proceed anyway.

The agent MUST NOT continue to Phase 1 without either (a) the live baseline or (b) the
user's explicit decision to proceed on unverified state. Do not silently degrade,
do not substitute a cached snapshot, and do not infer baseline content.


---

## Phase 3: Validation

Run the validation steps inline:

- `kubeconform` on the generated manifest
- `kubectl apply --dry-run=server` if cluster is reachable
- Confirm no CCNP duplication

Report the validation results explicitly.

- **Definition of Done:** a networking implementation is not done until the `net-probe` skill's live test battery runs green — load that skill before declaring completion.

## Phase 4: Review mode (CONDITIONAL — if the task is to review an existing CNP)

If the user's task is to review an existing policy rather than author a new one:

1. Run Phase 0 to load the live CCNP baseline.
2. Read the existing CNP being reviewed.
3. Run Phase 1 analysis against the existing CNP, treating it as the proposed design.
4. Rank every gap through the severity ladder below. Do not present unranked lists.
5. Run the L7/Envoy enforcement check on every policy carrying `rules: http:`.
6. Present findings as a structured report (severity, consequence, fix). Do NOT modify
   the policy unless the user asks.

### Severity ladder

Ordered CRITICAL → HIGH → MEDIUM. Each condition is mandatory — a row that fails its
condition is not a finding.

**CRITICAL**

- Removal or loosening of a default-deny baseline (or any policy in a namespace
  otherwise relying on it) — only a finding when no other policy in that namespace
  still provides equivalent isolation (e.g., an intentional swap for an equivalent
  policy is not a finding).
- Egress `toCIDRSet: [{cidr: 0.0.0.0/0}]` with NO `except:` carve-out for sensitive
  CIDRs (host-baseline, node/control-plane, management ranges).

**HIGH**

- Any `toEntities: world` rule on a port the workload's own declared design doesn't
  justify in one sentence.
- Missing namespace capability label on a namespace the workload relies on
  (`s3-client`, `gateway`, `metrics-scrape`) while its selectors assume the semantics
  that label grants; the missing label fails closed silently.
- Duplicate `egressIP` or overlapping `fromCIDRSet` across two policies for the same
  destination — one rule silently overrides the other; the resulting reachability set
  is not what either policy documents.

**MEDIUM**

- Missing egress lane for a flow the workload clearly needs (per its own description,
  webhook, backup, or metrics contract).
- Overly broad ingress (port ranges, nonexistent selectors, `fromEntities: world`
  for a port reachable from the gateway already).
- Missing DNS handling that relies on implicit `ccnp-global-dns-egress` semantics.
- CCNP conflict: two CCNPs overlapping the same namespace/port with contradictory
  selectors or ports.

### Applicability guard (deliberate, not omission)

Rows deliberately EXCLUDED from this ladder — single-node cluster per AGENTS.md,
no ClusterMesh participates, no `CiliumEgressGatewayPolicy` exists in the repo:

- ClusterMesh row of the source skill.
- `CiliumEgressGatewayPolicy` row of the source skill.

Reintroduce them only if the topology changes.

### L7 / Envoy enforcement check (first-class, not a footnote)

A CNP carrying `rules: { http: ... }` only enforces L7 policy if Envoy is actually in
the L7 proxying path (Cilium L7 LB/hareena). When the L7 proxy is NOT in the path, those
`http:` rules silently reduce to L4-only enforcement and any L7 filtering the author
intended is unenforced. This is a first-class check, because exactly 5 live policies
in this repo carry a real `rules:` + `http:` block:

- `infrastructure/controllers/core/security/openbao/base/networking/cnp.yaml:166`
- `apps/headscale/base/networking/cnp.yaml:35`
- `infrastructure/controllers/core/storage/longhorn/base/networking/cnp.yaml`
- `infrastructure/controllers/core/networking/cilium/base/networking/cnp.yaml`
- `infrastructure/controllers/core/system/flux-operator/base/networking/cnp.yaml`

The repo's live counter-example is `apps/forgejo/base/networking/cnp.yaml:36-46`: its
L7 `http:` block is deliberately STRIPPED under the F2 TLS-passthrough lane (comment at
line 38), so it does NOT carry L7 rules.

Do NOT modify those CNPs from this skill — flag them in the review report.

### Attribution

Severity-ladder condition taxonomy ported from
`VincentChuWaiChow/vanguard-frontier-agentic` @ `master`,
`skills/cilium/cilium-network-policy-review/SKILL.md` (Apache-2.0, attributed);
prose rewritten for this cluster. No prose imported verbatim.
