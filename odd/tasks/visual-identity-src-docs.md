# visual-identity + src-docs strategy

Feature doc for the decorative-identity track: Mercury banner, media contract,
visual-identity convention, src/ docs ladder (AGENTS amend + ADR-109).
Branch: `feat/README`.

## Specs

- S1: "me gustaría añadir algo de visuales y terminologíá de alquimia, para el lado 'artistico y visual decorativo' del homelab."
- S2: "no me gustaría meter demasiada metafora en descripciones de arquitectura y demas. Sino mas imagenes y nombres terminologicos, pero no decir que 'flux esta calcinando'."
- S3: "hagamos eso del 'docs/media'" — banner + research on agentic/code integration for repo media.
- S4: Mercury ☿ replaces the alembic motif ("con el mercurio empieza la obra y termina la obra").
- S5: vessel→workload mapping table "Rechazado por ahora" — "es meter terminología alquimica en documentacion tecnica? si es eso, abortalo."
- S6: src/ long-term docs strategy — "decidilo thoroughly. Quiza una combinacion de las 3. Es importantisimo" (AGENTS amend + convention + ADR).

## Tasks

- T1 (done): `docs/media/banner.svg` + `banner-light.svg` (Mercury emblem), README `<picture>` ref.
- T2 (done): `scripts/check-media.sh` + `tests/scripts/test-check-media.sh`, `media-signal` SIGNAL job in pr-gate.yaml.
- T3: `docs/conventions/visual-identity.md` (done 2026-11-01: promotes research → normative; records ☿, palette, SSOT, boundary; records mapping rejection).
- T4: `src/AGENTS.md` docs ladder amend (done 2026-11-01).
- T5: ADR-109 (done 2026-11-01) + INDEX row + superseded-note on `docs/research/alchemy-topology.md`.
- T6: checks all green 2026-11-01 (check-adr 6/6 local + 7/7 vs forgejo/main; check-media OK; test 5/5). No commit until asked.

## Log

- L1 (original request): "el homelab es 'athanor', asi que me gustaría añadir algo de visuales y terminologíá de alquimia, para el lado 'artistico y visual decorativo' del homelab. Deberiamos? como? o no es sitio para el README.md?"
- L2: user constraint S2; agreed: imagery + names, zero operational metaphors.
- L3: banner + SIGNAL gate decided (static SVG simple+dark; ROI-negative call on animated).
- L4: Mercury verdict YES (beginning/middle/end per Jung/Alchemical Studies; tria prima volatile spirit); alternatives rejected (☉ static goal, 🜍 one-sided, ouroboros overused).
- L5 (2026-11-01): mapping table REJECTED per S5; src strategy delegated per S6 — combination of three.
- Commits on feat/README (all pushed to forgejo): `ca7f813e` (banner+gate), `f73a0b47` (mercury redesign), `f9f66e1b` (bowl straightened, wordmark halo), `1545e76a` (visual-identity + ladder + ADR-109 + public README trim). Pre-PR rebase still required: pr-gate.yaml changed on both sides since fork (base-integrity warning 2026-11-01).
