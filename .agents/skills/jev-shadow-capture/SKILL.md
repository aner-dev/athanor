---
name: jev-shadow-capture
description: "Trigger: long ODD session, feed shadow router observability, log delegation pairs, shadow capture. Contribute paired consultation/action log lines for the jev shadow experiment: consult per delegation, log the pair, never act on it."
license: Apache-2.0
metadata:
  author: aner
  version: "0.1.0"
  status: experimental
  tags: "jev,shadow-router,observability,logging"
  adr: ""
---

# Jev Shadow Capture (feed the experiment)

Load this skill at the start of a long, delegation-heavy session to contribute
paired data to the jev shadow-router experiment. It never changes behavior:
consult, log the pair, proceed as usual.

## When to load

- The session will delegate to subagents several times (explorations, workers, verifiers).
- You want those delegations to count toward the shadow measurement (~50 pairs closes it).
- Sessions with no delegations (docs-only, inline work) contribute nothing — skip it there.

## Prerequisite

The `jev-decide-router` skill must exist in this checkout (it landed on main with
this slice). If it is missing, this session predates the merge: fall back to the
paste line from the ODD instead of this skill.

## Execution Steps

1. **Consult.** Per delegation, run `.agents/skills/jev-decide-router/jev_consult.py`
   with the delegation prompt on stdin (never as argv — argv is visible in `ps`).
   Single attempt, timeout 5s; failures degrade to silent skip (`decision: null`).
   The key is read from `~/.gentle-shell/agent/auth.json` in memory only.
2. **Log the pair.** The script appends the decision line to
   `~/.local/share/jev-shadow/decisions.jsonl` itself. You append ONE line to
   `~/.local/share/jev-shadow/actions.jsonl`:
   `{"prompt_hash": "<hash the script printed>", "action": "<model that did the work>"}`.
   Both lines are mandatory per delegation: if you cannot log the complete pair,
   skip the consultation. Never log prompt text or secret values — hashes only.
3. **Proceed.** Continue exactly as without the skill. The audit must show
   consult-without-act.

## Output Contract

Nothing user-visible changes. Contribution is complete when pairs accumulate;
the experiment coordinator announces the stop (~50 pairs) — then unload and
forget this skill.

## References

- `../jev-decide-router/SKILL.md` — the consultation instrument (shadow discipline lives there).
- Experiment doc + verdict live on the `feat/jev` branch until close.
