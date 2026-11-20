# Videogames as a polymath learning surface — approach reference

Status: Active approach reference (2026-11-18). Companion: `docs/conventions/metadata-enrichment.md`, `docs/guides/arr-stack-intent.md`. This document describes the intended learning system and compares it with the PKM's PanSofía intent. It is not a deployment claim and not a second glossary.

## 1. The ideal point, precisely stated

If the bytes are already on the host under `~/roms` and DuckStation is installed with its applied config, the reachable ideal point is:

1. Open DuckStation on the workstation.
2. Select the image (for example a legally obtained PS1 build of Resident Evil 2).
3. Play, with BIOS, memory card and save-states read from the emulator config directory.

That is a **local manual flow**, not a cross-machine “play button”. The repo deliberately keeps the cluster as the catalog/state plane and the workstation as the renderer/display/input plane; there is no single UI that launches a title remotely (`docs/guides/arr-stack-games-enveloping.md:11,15`).

What happens under the hood when the game starts:

- DuckStation reads OpenBIOS from the managed config; the host applier has already written 6 keys and left 3 unchanged, with no drift (`homelab.feat-sdrl-emu-as-code/odd/tasks/sdrl-emu-as-code.md:L3-L4`).
- Memory card and save-states come from `~/.config/duckstation/`, never from `media/games` (`upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md`; `apps/media/romm/base/README.md:20,26`).
- The ROM image is loaded by path; the DAT does not execute and does not grant anything — it only identifies bytes.
- The iGPU ceiling is real, but for PS1 the practical work is config and input, not raw compute.

The current smoke is 3/3 PASS, but the boot ran **with no disc image**; it proves firmware presence, applied config and a clean start, not a real game boot (`homelab.feat-sdrl-emu-as-code/odd/tasks/sdrl-emu-as-code.md:L3-L4`). That gap stays declared.

## 2. Resource and storage cost of the learning loop

| Item | Cost / class | Evidence |
|---|---|---|
| `romm-data` | **5 GiB**, holds artwork and uploaded saves/save-states; irreplaceable bytes | `apps/media/romm/base/README.md:20,26,107` |
| `romm-db-data` | **2 GiB**, renewable cache; a failed DB can be re-derived | `apps/media/romm/base/README.md:23` |
| OpenBIOS | **524,288 bytes**, signature at offset `0x78` | `upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md:110-119` |
| Restore fixture | 3 synthetic files (BIOS, memcard, save-state), byte-identical round-trip | `upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md:101-105,133-137` |
| Save-states / BIOS / app state | **irreplaceable**: Retain + snapshots **and** S3 `athanor-vault` | `docs/adr/129-arr-stack-games-leg.md:97-101`; `docs/adr/131-longhorn-lifecycle-classes.md:57-60` |
| Library media | snapshots only; re-adquirable by identity | `docs/adr/129-arr-stack-games-leg.md:99-101` |
| Available pool today | **271 GiB**; a 400 GiB corpus does not fit | `docs/research/videogames-storage-budget.md:9-23` |
| CHD/7z savings | explicitly **unmeasured** | `docs/research/videogames-storage-budget.md:138,210` |

Practical consequence: the learning loop is cheap in bytes (notes are text) and expensive in **guaranteed state**. Budget for the save/BIOS lifecycle, not for the ROM file.

## 3. The polymath/scientific learning approach

The purpose is not passive play. It is to turn each title into a citable work inside a long-term learning system, then connect works through authors, movements, techniques and reception.

### 3.1 Planes, reused from the domain-agnostic protocol

| Plane | In this lane | Owner |
|---|---|---|
| **P0 identity** | IGDB id (Wikidata fallback), platform slug, release identity | Library / catalog |
| **P1 bibliographic cache** | title, year, publisher/studio, cover, platform, credits that providers expose | Library / RomM |
| **P2 reception** | OpenCritic/Metacritic, rented and revocable | Not owned |
| **P3 criticism** | human reading, argument, interpretation | Vault |
| **P4 own reception** | what the operator learned and concluded | Vault |

The library owns P0+P1; the vault owns P3+P4; the library **never reads the vault** (`docs/guides/arr-stack-intent.md:19-27`; `docs/conventions/metadata-enrichment.md:22,48`). This asymmetry is what keeps a library manager from breaking when the personal vault moves.

### 3.2 Metadata fields needed for the author graph

Already defined or available: P0 IGDB id, P1 title/year/publisher/cover/platform, P2 OpenCritic/Metacritic, P3 named venues, P4 backlog (`docs/conventions/metadata-enrichment.md:62`; `docs/research/videogames-lane.md:59-60`; `apps/media/romm/base/README.md:66`).

Not yet defined — these are the additions this approach needs:

- `country_of_origin` — country and studio location, with a source ref.
- `soundtrack` — composer(s), label, release year, track list, with identity refs.
- `teams[]` — studio, director, designer, programmer, artist, with role and identity ref.
- `people[]` — person node used to connect works across franchises and genres.
- `movement/technique` — e.g. survival horror, fixed camera, tank controls, procedural design, with a vault MOC as target.

Individual person credits are a known upstream gap: IGDB exposes `involved_companies` but no person entity; MobyGames has role-classified and music credits but is paid (`docs/research/videogames-sources-index.md:51-55`). Therefore the person graph is a **vault-side construct** fed by P0/P1 identity, not a field RomM invents.

Example of the intended connection: a note for a person/director who worked on Resident Evil 4, God of War III and Bioshock becomes an atomic note in the vault; each game note cites that person by identity, and the games never read each other's notes. The hypothetical example is illustrative — the repo does not assert that those three titles share one creator.

### 3.3 Role of AI

AI can help with the *rented* part of the loop: propose candidate credits from P0/P1, draft questions, build a cross-title graph of people and techniques, and flag contradictions between sources. It must not write P3/P4 as if it were the operator's criticism. The invariant stays: “La identidad se acuña y se posee. La recepción se alquila y se revoca. La crítica sólo es legible por humanos.” (`docs/conventions/metadata-enrichment.md:22`).

AI output belongs in a staging note with provenance (`manifest.jsonl` URL + date + sha256, per `docs/conventions/metadata-enrichment.md:48,52,106`), not directly in the library catalog and not in the committed save state.

## 4. Comparison with PanSofía / Learning Intent in the PKM

The canonical term is **PANSOFÍA**. “PanShia” has no substantive occurrence in the vault; it is a spelling variation, not a second concept.

| Dimension | This games approach | PanSofía / Learning Intent in PKM | Verdict |
|---|---|---|---|
| Intention | Library exists for long-term polymath learning, not entertainment or accumulation (`docs/guides/arr-stack-intent.md:8`) | “aspirar a conocer de forma unificada la totalidad de lo real —de la ciencia al arte, filosofía y esoterismo incluidos— como una sola obra de aprendizaje de largo plazo” (`upstream:pkm/200 - memoria/SILO - pkm/glosario del vault.md:41-45`) | Aligned; games is a domain instance, not a separate goal |
| First question before archiving | Does this title answer a learning question? | “¿esto sirve a la `PANSOFÍA`?” then “¿cuál es su dominio?” (`upstream:pkm/AGENTS.md:22-25`) | Same gate; the repo phrase is a specialization |
| Admission | A work enters because a domain will cite it, not because it is good (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:29`) | Same source | The games lane must name the citing note before accepting the title |
| Direction of the bridge | Vault cites library by identity; library never reads vault (`docs/guides/arr-stack-intent.md:27`) | “La biblioteca nunca lee el vault” (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:38`) | Identical invariant |
| Ownership | Library P0+P1; vault P3+P4; P2 rented (`docs/conventions/metadata-enrichment.md:48`) | Five planes P0–P4 with the same asymmetry (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:46-55,63-69`) | Identical model |
| Author graph | `people[]` + MOC in vault; library supplies identity refs only | Ladder `PANSOFÍA → dominio → silo → MOC → nota atómica` (`upstream:pkm/200 - memoria/SILO - pkm/glosario del vault.md:45`) | Consistent; person notes are atomic, MOCs organise them |
| Storage discipline | Cost is a gate question; 271 GiB available, CHD savings unmeasured | “¿cuánto cuesta guardarlo?” and “¿cuánto cuesta leerlo?” are gate questions (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:31-43`) | Consistent; the repo adds concrete GiB and lifecycle classes |
| Learning intent phrase | No dedicated “Learning Intent” term in repo | Appears only as the author's verbatim phrase in `upstream:pkm/odd/tasks/lifeos-borrowing-verdict.md:106` | Treat it as prose, not a canonical term |

Known drift: the PKM bridge note still says `docs/conventions/metadata-enrichment.md` does not exist (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:95`). That was true on 2026-11-17 and is false now; the file exists. Reconcile that note in the PKM later — this reference does not edit the vault.

## 5. Operational sequence when the bytes are already on the host

1. Load the image manually in DuckStation; use the applied BIOS and config. This is the only currently proven path to play.
2. Keep saves and BIOS under the emulator config, with the irreplaceable lifecycle: Retain + snapshots + weekly S3.
3. Record P0/P1 facts in the catalog/manifest: identity, year, studio, platform, source ref and sha256. Do not rewrite media bytes to add metadata.
4. In the vault, create or update the atomic game note and cite the library by identity. Add the author/technique notes and link them through a MOC.
5. Use AI only to propose questions and candidate links from P0/P1; accept, reject and write the criticism yourself.
6. Do not expect automatic save sync, automatic publish, controller mapping or a cross-machine play button — none of those are implemented yet.

## Evidence index

- Repo intent: `docs/guides/arr-stack-intent.md:8,12,19-27,38-39,65-73`.
- Metadata protocol: `docs/conventions/metadata-enrichment.md:10,22,35,48-52,62,76,106`.
- Storage and lifecycle: `docs/research/videogames-storage-budget.md:9-23,138,210`; `apps/media/romm/base/README.md:20,23,26,107`; `docs/adr/129-arr-stack-games-leg.md:97-101`.
- Emulator proof and limits: `upstream:homelab.feat-sdrl-emu-as-code/odd/tasks/sdrl-emu-as-code.md:L2-L4`; `upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md:98,123-125,141-146`.
- PKM: `upstream:pkm/200 - memoria/SILO - pkm/glosario del vault.md:27,41-45`; `upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:29,31-43,46-55,63-69,95`; `upstream:pkm/000 - objetivos/enfoque polimata largo plazo.md:3`.
