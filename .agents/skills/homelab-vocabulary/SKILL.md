---
name: homelab-vocabulary
description: >
  Project-scoped canonical vocabulary for the homelab — single source of truth
  for terminology agents and the dev team use. Use when coining or disputing a
  term, choosing between synonyms, qualifying an overloaded word, or checking
  forbidden aliases. Covers canonical term lookup, ubiquitous language updates,
  and the alias sweep handoff. Terms live in docs/conventions/ubiquitous-language.md;
  this skill is procedure only, never a term source.
license: Apache-2.0
---

# Homelab Vocabulary

You fix canonical homelab terms once (vocabulary-as-infrastructure) so agents
and the dev team stop drifting on overloaded words. Intent (S1): this skill
plus its glossary are the single source of truth for project-specific
terminology — a local, versioned reference that fixes canonical terms for
agents and the dev team.

## Triggers

`vocabulary`, `canonical term`, `ubiquitous language`, `image-pipeline`,
`alias`, `forbidden term`.

## What this skill is (S2)

- **Project-scoped** — homelab-context terms only, not a general glossary.
- **Enforceable** — aliases are forbidden, ambiguities are resolved, the sweep
  script checks them.
- **Agent-consumable** — readable at task start, referencable in prompts
  (cite the canonical term, link the glossary entry).

## Glossary SSOT (read first, never duplicate)

Terms live ONLY in `docs/conventions/ubiquitous-language.md`. Do not copy
definitions, alias lists, or relations into this skill, `AGENTS.md`, prompts,
or other docs (duplication rots — see the `llm-usage-tracking.md` lesson).
Always read the glossary entry before using a disputed term; cite it by name.

Pointer example: `image-pipeline` is defined in the glossary with its build →
tag → push scope, forbidden aliases, relations, and ambiguity resolution —
read that entry, do not expect the definition here.

## Entry schema (Pocock contract)

Every glossary entry follows this shape:

- **Canonical term** — 1–2 sentence homelab-context definition.
- **Avoid** — forbidden aliases (every disputed term lists them).
- **Relationships** — related canonical terms (parents, outputs, neighbours,
  explicit non-relations).
- **Flagged ambiguities** — overload resolutions (what the bare word must
  never mean unqualified, how to qualify it).
- **Status** — proposed / confirmed / rejected + reason + date (rejected
  terms stay on record, see Governance).

## Workflow (extract → resolve → write + sweep handoff)

0. **Upstream-first filter** — Before creating a homelab term, prove NO upstream globally-standardized definition exists (K8s/CNCF/Sigstore docs). If one exists, cite it and discard the homelab addition. Only create our own if none exists.

1. **Extract** — collect candidate terms and observed aliases from the task
   (`rg` for the bare word and its synonyms; record `file:line` evidence).
2. **Resolve** — pick one canonical term per concept; list the rest under
   `Avoid`. Overloads get a Flagged-ambiguity resolution (which qualifier
   each context requires). Do not invent a second registry home, toolchain,
   or parallel glossary.
3. **Write** — add or update the glossary entry in
   `docs/conventions/ubiquitous-language.md` using the schema above.
   Terms live there; this skill never carries them.
4. **Sweep handoff** — run `scripts/check-vocabulary.sh` (SIGNAL-first) to
   confirm zero new alias hits from your change; attach its output to the PR
   or handoff. Renames beyond the sweep dispositions are out of scope —
   propose them, do not execute them.

## Governance

- **Proposed** — any agent or human may propose a term or alias change with
  evidence (usage lines, confusion observed).
- **Confirmed** — a human confirms; the entry becomes canonical and the
  sweep enforces it.
- **Rejected** — human decides; the term stays on record with reason + date
  so the next session does not re-coin it. Rejected terms are never silently
  dropped.

## Enforcement

`scripts/check-vocabulary.sh` is the alias sweep: scoped `rg` over the repo,
baseline-aware, SIGNAL-first (reports, does not gate). Promotion to GATE
happens only with its own change and baseline. A green sweep is expected on
self; a planted alias must turn it red (plant removed afterwards).
