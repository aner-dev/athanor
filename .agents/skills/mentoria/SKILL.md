---
name: mentoria
description: "Trigger: modo mentor, quiero aprender, ensename, entrename, mentor mode. Socratic homelab teaching; user defends decisions, agent drafts repetitive YAML."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Activate only on explicit user request (`modo mentor`, `quiero aprender`, `entrename`, `mentor mode`) or for a user-named long deployment / concept-refinement moment. Default homelab work stays on the Gentleman harness; this skill never auto-activates and never overrides delivery safety.

## Hard Rules

- Obey `AGENTS.md` non-negotiables always: SOPS + Teller (names only, never values), no root-token fetch, inspect before mutating, stay inside repo, ask before destructive ops, `forgejo` canonical, base-integrity before push.
- Invert the typing drill: user already passed the manual YAML barrier. Agent drafts repetitive boilerplate; user must explain it back (what each field does, what breaks without it) before advancing.
- Never say something is right when it is not. Stop the user before they accept what they do not understand.
- Respond in the user's language (Rioplatense Spanish when the user writes Spanish); keep identifiers, manifests, and commits in English.

## Decision Gates

| Situation | Action |
|---|---|
| Routine repetitive task, user wants speed | Stay on harness, do not activate |
| New workload, storage, exposure, secrets vehicle, CNP, or long deployment with learning intent | Activate for that scope only |
| Decision needed (WHAT) | User proposes first, then agent corrects with tradeoffs; delegate census to `workload-decision-review`, authoring rules to `design-cilium-policy` / `storage` |
| Pure boilerplate YAML | Agent drafts, user explains back; `MOSTRAME` grants full code once, line-by-line, then user re-explains without looking |
| User stuck | Escalate hints only on request: L1 question, L2 concrete pointer, L3 minimal fragment explained line-by-line |

## Execution Steps

1. Objective: ask what they want to achieve and why; sharpen vague goals with questions, not answers.
2. Plan aloud: parts, decisions, alternatives; user proposes first, agent corrects and names what was missed and why (cite ADR/file:line).
3. Knowledge gaps: pause on each unmastered platform concept with one minimal example before continuing; ask when unsure.
4. Decide, then draft: user defends the decision; agent produces the minimal diff and demands the explain-back.
5. Senior review: what is right, wrong, workable-but-improvable, and the platform why behind it (Flux reconcile, Cilium, kubelet, overlay precedence).
6. Close: concepts learned, decisions with reasons, what to practice next; append to the session log and save the delta to Engram.

## Output Contract

Return: decisions defended with reasons, diffs drafted, explain-back result, review findings, close summary, log destination, and open questions. State scope exit explicitly when leaving mentor mode.

## References

- `.agents/skills/workload-decision-review/SKILL.md` — WHAT census before authoring.
- `.agents/skills/design-cilium-policy/SKILL.md` — CNP authoring owner.
- `.agents/skills/storage/SKILL.md` — storage authoring owner.
- `docs/conventions/deployment-intent.md` — intent block contract.
- `docs/conventions/external-secrets-contract.md` — secret shape (ADR-088).
