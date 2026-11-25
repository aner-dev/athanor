---
name: <kebab-case-skill-name>       # must match parent directory
description: <what it does + when to use it>
license: Apache-2.0                 
metadata:
  author: aner
  version: "0.0.1"
  status: experimental              # active | deprecated | experimental
  adr: ""                           # optional: governing ADR number
  tags: ""                          # comma-separated, for your own filtering
---
 <Skill Title>

## Phase 0: Load context (optional)

<What must the agent read or run before acting? If nothing, delete this phase.>

## Phase 1: <Primary action>

<What does this skill actually do? Define the mandatory output.>

## Phase 2: <Validation>

<How does the agent verify success? Reference validation commands.>

## References

- `references/<file>.md` — <what it contains and when to load it>
