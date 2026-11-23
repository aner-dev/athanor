# Transcript pipeline starter

A fresh session starts here. Normative contract: [transcript pipeline SSOT](../conventions/transcript-pipeline.md). Do not restate conversation history; write durable state to the [empty handoff file](../../odd/spoken-source-curation/handoff/next-session.md).

## Read in this order

1. [Transcript pipeline SSOT](../conventions/transcript-pipeline.md) — decision, stage contracts, roles, evidence, P3/P4 and RAG boundary.
2. `odd/spoken-source-curation/handoff/next-session.md` — empty structured continuation file; fill it as work proceeds.
3. `odd/tasks/spoken-source-curation.md` — task status only; do not edit the ODD.
4. [Curation and retrieval decision record](../research/spoken-source-curation-retrieval.md) — why ASR is not private raw, Engram plugin verdicts, audiobook dedup/cost.
5. [Spoken source lookup](spoken-source-lookup.md) — surfaces, ranking, `--source-id` and citation contract.
6. `python3 scripts/spoken-source-curate.py --help` and `python3 scripts/spoken-source-lookup.py --help` — exact flags before running anything.

## Current safe boundary

Read-only work is open: SSOT, guides, ODD status, helper `--help`, curator `--check`/`--dry-run`, and lookup. Closed without a fresh, named authorization: `--apply`, any vault write, private raw, credentials, network fetches, ABS/core changes, ODD edits, commits, pushes, and Qdrant/vector work. La Fórmula is excluded by prior operator decision; do not process it as an example.

**Audiobook staging hold:** PKM has staged seven audiobook snapshots, worksheets and capture stubs with `source_id = audiobook:<ABS uuid>`; do not start ASR for them. The specs' `pkm.dedup: gap` is stale because the vault already has notes such as `banquete.md`, `criton.md`, `extractos - criton.md`, `sobre la brevedad de la vida.md`, `MOC platon.md` and `extractos - dialogos I platon.md`. Refresh the workstation-side dedup gate first. Also resolve pending `sha256`, duration, model and narrator metadata; one Séneca spec says "nuestro narrador" while its description says Artur Mas. Stage-only artifacts are not ASR authorization.

## Read-only commands

From `/home/aner/workspaces/homelab.feat-spoken-source-curation`:

```sh
python3 scripts/spoken-source-curate.py --help
python3 scripts/spoken-source-lookup.py --help

python3 scripts/spoken-source-lookup.py \
  --vault /home/aner/pkm \
  --query 'vigilante' \
  --source-id 'youtube:qjz_07-DvE0' \
  --scope all --limit 10 --format text
```

The curator input must be a normalized transcript: scalar frontmatter with `id`/`source_id` matching the requested id, optional `language` (`en`/`es`), `model`/`transcript_model` and `date`/`date_created`, then a body containing only `[HH:MM:SS] text` lines and blanks. The pre-existing Shawn Ryan intake note under `/home/aner/pkm/001 - captura/spoken-library/videos/` is a draft with headings and prose; it is **not** directly curator-valid input. Prepare a separate normalized transcript before `--check`.

For a **new** source (replace the four operator-owned values; never reuse an existing `source-id`):

```sh
python3 scripts/spoken-source-curate.py --check \
  --transcript /absolute/path/to/normalized-transcript.md \
  --title 'New source title' \
  --source-url 'https://example.invalid/new-source' \
  --source-id 'podcast:new-source' \
  --out-dir /home/aner/pkm \
  --language en --model faster-whisper/base --snippet-count 5

python3 scripts/spoken-source-curate.py --dry-run \
  --transcript /absolute/path/to/normalized-transcript.md \
  --title 'New source title' \
  --source-url 'https://example.invalid/new-source' \
  --source-id 'podcast:new-source' \
  --out-dir /home/aner/pkm \
  --language en --model faster-whisper/base --snippet-count 5
```

`--check` prints one validation line with `sha256` and snippet count; `--dry-run` prints the four planned artifact paths and writes nothing. Both fail with `error: ...` and a non-zero exit before any write. `--apply` is intentionally absent here.

## What exists after the Shawn Ryan curation

Stable example identity: `youtube:qjz_07-DvE0`, URL `https://www.youtube.com/watch?v=qjz_07-DvE0`, snapshot `sha256` `0dfc1f2b525dc146aedb6b2424f2af11a19e9fdf35a95c0f6adfc40a1bee9f0a`. The common path prefix below is `/home/aner/pkm/anexos/fuentes-audio/`.

| Artifact | Path |
| --- | --- |
| Raw intake note (pre-existing, immutable) | `/home/aner/pkm/001 - captura/spoken-library/videos/youtube-qjz-07-dve0-ryan-montgomery-1-ethical-hacker-who-hunts-child-predators-catches-one-live-on-podcast-srs-56.md` |
| Frozen source snapshot | `youtube-qjz-07-dve0-ryan-montgomery-1-ethical-hacker-who-hunts-child-predators-catches-one-live-on-podcast-srs-56.md` |
| Snippet worksheet | `youtube-qjz-07-dve0-ryan-montgomery-1-ethical-hacker-who-hunts-child-predators-catches-one-live-on-podcast-srs-56.worksheet.md` |
| Capture routing stub | `/home/aner/pkm/001 - captura/2026-11-23-youtube-qjz-07-dve0-ryan-montgomery-1-ethical-hacker-who-hunts-child-predators-catches-one-live-on-podcast-srs-56.md` |
| Provenance line | `/home/aner/pkm/anexos/fuentes-audio/manifest.jsonl`, keyed by `youtube:qjz_07-DvE0` |
| Seven atomic notes | `/home/aner/pkm/200 - memoria/SILO - sociedad/`: `base-publica-de-presuntos-agresores-y-riesgo-legal.md`, `prueba-vigilante-y-desestimacion-fiscal.md`, `demostracion-de-solicitud-sexual-en-chat-de-adolescentes.md`, `rechazo-de-medios-y-autoridades-ante-filtracion.md`, `explotacion-de-un-sitio-de-abuso-para-extraer-datos.md` |
| Seven atomic notes (continued) | `/home/aner/pkm/200 - memoria/SILO - psique/muertes-por-sobredosis-y-becas-de-tratamiento.md`, `/home/aner/pkm/200 - memoria/SILO - programming/osin-y-senales-reutilizadas.md` |

Coverage caveat: seven notes are selected evidence over roughly 1,520 timestamped lines, not complete atomization. Do not describe the episode as fully extracted.

## Adding a new source — checklist

- [ ] Human admits the source and records the dedup decision; matching text means no ASR.
- [ ] Transcript has strict frontmatter and a body of timestamp-only lines; language and model are declared.
- [ ] `source-id`, title, URL and out-dir are chosen; no duplicate id in `manifest.jsonl`.
- [ ] `--check` and `--dry-run` pass; paths and snippet count are reviewed before any write.
- [ ] With explicit authorization, `--apply` creates new files only; human reviews the worksheet and drafts atomics with quotes, timestamps and `[!]` gaps.
- [ ] Lookup uses `--source-id`; answers cite the frozen snapshot path and timestamp; the handoff file carries current state only.
