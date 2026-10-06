# ODD Backlog: secrets-ops skill pair (indexed, from verified procedures)

**Route:** unbranched backlog — starts ONLY after `fix/openbao-transit` is CLOSED green (these skills distill procedures that must exist and work first; writing them from theory would be fiction).
**Authorized by:** user 2026-10-06 (third-party ESO skill evaluated and rejected as loop content: supply-chain + pinning ethos + generic-only coverage).
**Launch gate:** fix track TIL exists (the raw material), PR #1 merged (flow proven), runner registered with clean token (rotation done).
**TDD:** not applicable. Verification = skill review against live evidence (every command in the skill must cite the incident that proved it).
**Delivery strategy:** 1–2 work-unit commits (one per skill, or single commit if genuinely thin). Conventional commits only, no attribution.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (TIL lines, ESO manifests, seed script, ADR-029 boundary), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** TWO thin skills, cross-indexed, homelab deltas ONLY — generic ESO/Vault mechanics get READ once from upstream docs and attributed, never copy-pasted wholesale, never npm-linked executable content in the loop.
- `external-secrets-ops`: ClusterSecretStore + ExternalSecret lifecycle against OpenBao (NOT Vault — name the differences where they bite); refreshInterval conventions here (1h observed); force-sync annotate procedure; `secret/` vs `secret/data/` path rule; env-stale vs volume-fresh + Reloader with local stakater (record PER WORKLOAD which pattern each app uses — runner reads files at startup = needs restart; volumes refresh ~60s); full-set put replace-semantics (TODAY's tuition); trailing-newline hygiene (`tr -d`, `@file` with 0600, shred); rotation runbook with KeePassXC ceremony + full-set puts; lengths-not-values doctrine (B64LEN/probe counts, never decode — independently converged by upstream troubleshooting guides, cite donot embed); audit checklist adapted (no plain Secrets in git, store-per-scope, least-path policies).
- `openbao-secret-ops`: seal/store/sync/token read workflow; metadata-free vs ceremony-needs-user gates (seal status, policies, sync conditions: agent-safe; payloads, tokens, unseals: user-only handoff); redaction rules INCLUDING Engram (a value in memory is a timestamped leak); verify-before-mutate; SOPS-vs-ESO boundary per ADR-029 (ESO never delivers the unseal token — circularity proof in one paragraph).
- Explicitly OUT: third-party skill installs/links (rejected — supply chain + floating updates vs pinning ethos), Vault-generic content without local delta, parked tracks' files, secret VALUES anywhere (examples use `...` placeholders and `@file` patterns only). AGENTS.md + opencode.json untouched (the boundary line about values already covers it).
**Reference:** fix track TIL (raw material); `mise/tasks/cluster/podman-login-forgejo` (secret-tool precedent); ADR-029 (SOPS-over-ESO boundary); ADR-045/040/061 (adjacent SSOTs these skills must not contradict); upstream ESO docs (read-once source, attribute don't embed).

## Step 0 — verify inputs (do NOT skip)

1. Fix track CLOSED with TIL present (procedures exist and are proven, not theorized).
2. `rg -l "npm install|skills-link|k8s-agent-skills" .opencode/ mise.toml` (expected: zero hits — no third-party loop content installed behind our back; if present, STOP and report).
3. No other open worktree owns `.opencode/skills/`.

## A — external-secrets-ops (thin, evidence-cited)

1. Write `.opencode/skills/external-secrets-ops/SKILL.md` (activation, hard rules, decision gates, execution steps, output contract — mirror house skill shape; every procedure cites the incident line that proved it).
2. Commit: `feat(skills): add external-secrets-ops with rotation runbook`.

## B — openbao-secret-ops (thin, indexed)

1. Write `.opencode/skills/openbao-secret-ops/SKILL.md` (same shape; indexes the ESO skill where planes touch; redaction section names chat, files, commits AND memory explicitly).
2. Commit: `feat(skills): add openbao-secret-ops with ceremony gates`.

## Acceptance criteria

- Both skills load (spot-check in one session each); no third-party content in the loop.
- Every command traceable to fix-track evidence; zero secret values in either file (grep for `...` placeholders only + `@file` patterns).
- `scripts/check-adr.sh` PASS (no ADR touched — guides/skills only, by design).
- Follow-ups (NOT this task): ADR for autounseal single-origin (refine track owns); Vaultwarden revisit (only on team/sharing need).
