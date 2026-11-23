# Harness analysis: 2026-11-23 incident and delivery chain

Status: Accepted analysis. Date: 2026-11-23.
Method: retrospective review of the live commands, PR chain, ODD artifacts and subagent outputs from the 2026-11-23 literature/ROMM/platform work. No new live probe was executed for this analysis.

## Executive verdict

The harness performed well on continuity and evidence retention: ODD documents, Engram mirrors, todo transitions and per-task handoffs made a very long session resumable. It performed unevenly on verification routing and delivery economics: independent verifier admission was easy to miss, helper probes sometimes produced no evidence in linked worktrees, PR bodies drifted as `main` moved, and eight PRs landed from a chain whose individual slices were far larger than the ~400-line review target.

The highest-value changes are not new machinery. They are sharper declarations (`Risk`, lane, commit, evidence), earlier identity/path probes for network and storage incidents, and a rule that "health" is only measured from the consumer path that failed.

## What worked

### ODD continuity

- The feature document `odd/tasks/literature-realm.md` captured verbatim requests and decisions; each fix appended a dated `L` entry. That was the only reliable chronology across compaction and many worktrees.
- New lanes were created before writes (`docs/gost-egress-plan`, `feat/gost-v3`, `docs/chaptarr-live-attestation`, `fix/vaultwarden-ext-authz-restore`, `fix/longhorn-instance-manager-s3`, `docs/harness-incident-retrospective`).
- Engram mirrors gave compact recovery points; final mirrors `2298`, `2302`, `2310`, `2316`, `2329`, `2345` cover the PR chain, live attestation, cordon recovery, credential blockers, network fix and ROMM drill.
- Todo state stayed aligned with verified work. Blocked tasks were named with the exact human condition (`limpia`, token, corpus, credential), not hidden as pending.

### Delegation triggers

- The evidence-budget rule fired correctly before writing this analysis: one `gentle-ai-explore` returned a bounded path map instead of the parent re-reading dozens of docs.
- The context backstop fired at ~150k tokens and delegated the next multi-step diagnosis unit. Parent retained only the final synthesis and durable writes.
- Independent verification was correctly used for the Vaultwarden auth restoration (`Risk: item 2`) and for the Longhorn Cilium change (`Risk: item 2`). Both caught real issues.

### Human gates

- Ambiguous product decisions were asked once with compatible tools (reader deferral, AA/VPN scope, proxy scope, W7/W8/W9 corpus, snapshot retry names).
- Exact-token decisions used `ask_user_choice` (mint nonce), never free text.
- Destructive cleanup of orphan PVs had a narrow, explicit confirmation with counts and preserved-object list.

## What failed or nearly failed

### 1. Verifier admission depends on a formal Risk line

A verifier launch was refused because the task text did not contain a supported `Risk: item N` declaration. This is not a provider defect; it is a declaration discipline requirement. The next launch included `Risk: item 2 (auth/guard)` and was admitted.

**Rule to adopt:** when the diff changes auth, network policy, contracts, AGENTS, skills or conventions, write `Risk: item N (...)` on its own line before delegating verification. Do not add a fake Risk line merely to get a verifier; declare it only when the item genuinely applies.

### 2. Helper verification can produce zero evidence

In linked worktrees, helper verifiers repeatedly failed with `unsupported repository: ordinary single-root Git directory required`. They still returned prose. The parent had to read the output and fall back to inline checks or clean tar copies.

**Rule to adopt:** a verifier result is valid only if it names executable probes and outputs. "Ran verifier" is not evidence. If the helper executed zero probes, say so and run the focused check inline once; do not retry the same helper in the same shape.

### 3. CI status is not a single glyph

Monitors sometimes printed only auth lines or an empty status after credential expiry. Direct `status` checks showed `pending` when a job list showed all GATEs green. Counting check glyphs or trusting one combined state is unsafe.

**Rule to adopt:** read the workflow run, then the job list, and separate GATE from SIGNAL. Merge only when all applicable GATEs are green. A SIGNAL may remain pending or red without blocking, but must be reported. If the monitor emits an empty state, stop it and perform one direct authenticated check; do not poll blindly.

### 4. Credential ceremonies are route-sensitive

`gt` worked over the wrapper earlier, then failed with "no such host" and later with missing `BAO_TOKEN`. SSH push continued to work. Root auth was needed for writes; session child expired in long shells. The Forgejo mint attempt failed with 403 because the admin token lacks `write:admin`; no value was created.

**Rule to adopt:** in long sessions, re-auth per bounded command batch and keep the token in that shell only. Treat 403 on admin token routes as a scope fact, not a retry cue. Never rotate a credential without the request → nonce → ack → mint → verify-by-effect sequence.

### 5. Base drift becomes stale noise, not a blocker

`forgejo/main` moved several times during the PR chain. Fresh reviews flagged branches as behind even when base-integrity passed and the drift had no file overlap. The repo doctrine says a stale signal is not a gate.

**Rule to adopt:** run base-integrity, record `stale` as SIGNAL, and only merge-catch up when the branch is actually conflicted or the reviewer requires a fresh head for a semantic reason. Do not chase every base movement with rebase; shared branches use merge-only.

### 6. Review workload exceeded the slice target

The PR chain landed many reviewable units, but several branches carried hundreds of commits and tens of thousands of authored lines versus `main`. The cohesive unit was defensible; the review cost was not.

**Rule to adopt:** record the slice boundary explicitly in the feature document when a delivery exceeds ~400 authored lines, and prefer separate research/runtime PRs when the areas are independent. The work-unit commit rule was respected inside slices; the parent chain still became large.

### 7. Health checks must originate at the failing consumer

RustFS looked healthy from the host (`TCP open`, `HTTP 403`) while Longhorn engine traffic was still denied. CoreDNS looked healthy after uncordon, but PVC failure persisted through Cilium and storage scheduling. A green component-local probe is not an end-to-end verdict.

**Rule to adopt:** name the failing consumer path and probe from that identity/pod. For network policy, use Hubble/Cilium endpoint identity, not only TCP from the node. For storage, read the Longhorn Node CR and `storageScheduled` before deleting anything.

### 8. Script contracts need real-run geometry

The drill failed twice for reasons unrelated to the backup: `WaitForFirstConsumer` ordering and an overly strict ownership assertion. Both were invisible to `bash -n` and only appeared after snapshots were ready.

**Rule to adopt:** a validation script that mutates cluster state must encode topology invariants (first consumer before Bound wait), security-context constraints and legacy-ownership allowances in its own contract, then be exercised once end-to-end before being declared durable.

## Concrete improvements to fold into skills and conventions

| Area | Improvement | Why |
| ---- | ----------- | --- |
| Storage skill | Add a Longhorn restore-drill lane: snapshot readiness, WFFC ordering, `storageScheduled`/`storageReserved` arithmetic, orphan `Released` PV proof before deletion. | Three restore retries were caused by these exact gaps. |
| Cilium skills | Add "identity allowlist before selector" and "prove from consumer path with Hubble" steps. | `longhorn.io/component` looked correct but was never in identity. |
| Chaptarr skill | Record live image has no `curl`; `/dev/tcp` fallback and chunked decode; forbid `wget --header`. | Key-safe API reads depended on this. |
| Credential skills | Treat 403 on mint admin routes as terminal for that path; never infer a value was written. | No value was created, and the boundary stayed intact. |
| ODD/harness | Require `Risk: item N` on verifier handoff when touching contracts; require verifier output to name probes. | Verifier admission and helper limitations cost cycles. |
| CI convention | Define GATE-vs-SIGNAL read procedure and stale-base handling explicitly for stacked PRs. | Mixed pending/success signals caused ambiguity. |
| Postmortem convention | Keep `0:568` style unknowns as declared unknowns unless source comparison is authorized. | Robust rule accepted the data without pretending provenance was proven. |

## Open harness questions

- Should helper verifiers be configured with a Git worktree-safe mode, or should the repository simply require tar-copy verification in linked worktrees?
- Should stacked chains with >400 authored lines require an explicit slice-boundary row in the feature doc before the first PR is opened?
- Should `docs/research/INDEX.md` gain a stable "fix catalogue" section separate from incident chains, now that these catalogues are recurring?
- Should agent-facing skills carry a machine-readable `Risk:` hint so delegation can auto-declare the correct item?

## Decision matrix for the next similar incident

| Situation | First action | Do not do |
| --------- | ------------ | --------- |
| Single-node cordon + DNS/PVC failures | Check `spec.unschedulable`, node event, CoreDNS, instance-manager, CSI socket. | Restart random workloads. |
| S3 upload timeout from Longhorn | Probe from instance-manager; inspect Cilium endpoint identity and Hubble verdict. | Trust host `curl` as health proof. |
| Cilium selector not matching | Read `cilium-config` label allowlist and endpoint identity labels. | Add `fromEntities: all`. |
| Longhorn `insufficient storage` | Read `storageAvailable`, `storageReserved`, `storageScheduled`, floor percentage. | Delete data-bearing PVCs. |
| Restore PVC Pending | Check storage class binding mode; create consumer first for `WaitForFirstConsumer`. | Wait indefinitely for Bound. |
| Credential mint 403 | Record scope fact, stop, ask for human path. | Retry with broader scope or cache a value. |
| Verifier refused | Check for supported `Risk: item N` line and honest applicability. | Add a fake risk line to force admission. |

## Final assessment

The session's durable outcome is stronger than its process: the cluster is healthier, the ROMM gate is proven, and the harness now has concrete evidence for improvement. The next iteration should optimise for less ambiguity per handoff, not more automation. Specifically: declare risk, prove from the consumer, separate GATE from SIGNAL, and keep every destructive step narrow enough to name in one sentence.
