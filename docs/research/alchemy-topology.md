# Alchemy Topology — Platform Brand Reference

> Note 2026-11-01: promoted to `docs/conventions/visual-identity.md`
> (normative). Two amendments on promotion: the §Mapping vessel→workload
> table is REJECTED (alchemy terminology inside technical documentation —
> see ADR-109); the alembic motif (§Visual direction) is superseded by the
> Mercury ☿ emblem. This file stays as history; authority moved forward.

Status: research. Feeds the portfolio T2 brand layer (`odd/tasks/portfolio-site.md`
L12), the future repo README track (Engram `repo-readme-brief`), and T9 content.
Narrative layer only — see "Naming rules" for the hard boundary.

## Sources

- Athanor: furnace giving uniform, constant heat for digestion; called
  *piger Henricus* ("Slow Henry") — once filled, it burns long unattended; Greek
  gloss "giving no trouble". Also "philosophical furnace", "furnace of arcana".
  (Wikipedia `Athanor`; Wiktionary; Khunrath 1599/1603 via Heidelberg.)
- Opus Magnum (Great Work): working the *prima materia* into the philosopher's
  stone; stages *nigredo* (blackening) → *ablutio/albedo* (washing/whitening) →
  *rubedo* (reddening, gold). (Wikipedia `Magnum opus (alchemy)`; Newton's
  Chymistry glossary, Indiana.)
- Vessels: *alembic* (distillation head — dome, gutter, beak — for volatiles),
  *cucurbit* (the gourd holding the matter), *retort*, *crucible*, *matula*.
  (alchemywebsite.com apparatus plates; Newton glossary.)
- Operations table (Kircher, *Mundus Subterraneus* 1665): furnaces vs. vessels vs.
  operations are distinct ranks — the taxonomy this note borrows.
- *Solve et coagula* (dissolve and coagulate): break down, reconstitute purer.

## Hierarchy (superior → subordinate)

1. **Opus** — the Work presented to the world. Governs everything; nothing
   outranks the Work. The portfolio site IS the opus: raw matter in, gold out.
2. **Laboratory** — the place where the Work happens. The cluster / homelab.
3. **Athanor** — the self-sustaining furnace at the lab's center. The platform:
   one node, uniform heat, "giving no trouble". The name stays here — it is
   central, not supreme, and that is the point.
4. **Vessels** — workloads, each transmuting one matter. Alembic (distills),
   retort, crucible (endures fire), cucurbit (holds).
5. **Azoth** — transversal, rank-free: the universal agent/mediator. GitOps/Flux:
   transmutes declared state into live state. Never a component name.

So the "hierarchically superior object" the brand question asked for is the
**Opus**, not a bigger furnace. The platform keeps the name `athanor`; the
portfolio is the Work it fires.

## Mapping (proposed, docs session decides final)

| Alchemy      | Platform                                    |
|--------------|---------------------------------------------|
| Laboratory   | the cluster / homelab category              |
| Athanor      | the platform (single node, self-run)        |
| Alembic      | `status-api`: distills the decision corpus  |
| Crucible     | Longhorn / stateful data: endures the fire  |
| Watchman ops | prober, dashboards: the gauges on the bench |
| Azoth        | Flux/GitOps: declared → live                |
| Prima materia| raw toil, manual ops, undifferentiated logs |
| Nigredo      | incidents, outages, postmortems (the black) |
| Albedo       | curation + redaction (the washing)          |
| Rubedo       | publication: portfolio, README (the gold)   |
| Opus         | the portfolio site itself                   |

Nigredo → albedo → rubedo is the intended arc of `/incidents` → T2 allow/deny →
publication, and of `/colophon`.

## Naming rules (hard boundary, pragmatism)

1. Identifier triad (closed, portfolio ODD L12): person **Leandro Etcheverry** /
   handle `@aner`+`anerleon` / platform `athanor`. Repo converges on `athanor`
   (Forgejo canonical untouched; GitHub renames to it).
2. **Brand in prose, boring in identifiers.** Alchemy lives in display names, doc
   headers, site theme, README narrative. Selectors, label keys, secret paths,
   component and workload names stay descriptive and grep-able — the 3AM rule.
   Balance test for every coined name: does it survive a tired grep at 3AM? If
   not, it belongs in prose, not in YAML.
3. No renames of existing components for theme reasons. Ever.

## Visual direction (cheap, no frontend project)

- Accents: furnace amber / crucible gradient; alembic silhouette as motif, not logo.
- Diagrams keep the technical mermaid style; alchemy enters via captions and section
  framing, not via custom rendering.
- README + `/about` + `/colophon` carry the furnace/Work language; everything else
  stays plain. (Scope guard: portfolio ODD L8.)

## Open questions (for the docs session)

- Final vessel→workload mapping (table above is proposed).
- Badge backend (kromgo-pattern endpoint): where off-cluster does it run — shared
  host with the T6 prober is the lead option.
- Apex hub page visuals once the T4 follow-up lands it.
- Whether `Solve et coagula` earns a place in the README tagline or stays a
  footnote. Lean footnote.
