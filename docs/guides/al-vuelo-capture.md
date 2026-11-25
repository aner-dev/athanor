# Guide — captura al vuelo con locator y voz

Operational front door for the T1–T5 bridge. Normative rules live in
[`docs/conventions/al-vuelo-capture.md`](../conventions/al-vuelo-capture.md);
the frozen-source contract lives in
[`docs/conventions/transcript-pipeline.md`](../conventions/transcript-pipeline.md).

## What happens

The operator names a work, chapter and page (and optionally a fragment),
records a short audio idea, and the bridge delegates speech-to-text to the
**existing** `podcast:transcribe` pipeline. No new ASR model, no Komga fork,
no reader highlight, no OCR/vision and no live cluster is involved. For
cómic/manga the whole method is "página + idea hablada": **sin OCR ni visión**
— the note records the page the operator said and the idea they spoke.

## Prerequisites

- A locator JSON file with `work_id`, `kind`, `chapter`, `page`, `sha256`,
  `progress_source` and optional `fragment`. Compute `sha256` from all other
  fields with `locator.digest_for()`; a mismatch fails closed.
- A works registry JSON (`schema_version: 1`, `works` map) with `title`,
  `author`, `language` (`es`/`en`), `kind` and `komga_book_id` for the work.
- A local audio file. The Whisper module stays the existing pipeline default
  unless a test injects a fake through `--whisper-module`.
- A vault root passed explicitly with `--vault`. There is no default and no
  home-relative fallback. Tests use a fresh system temp directory.
- Komga read state exposed through the one process environment:
  `AL_VUELO_KOMGA_BASE_URL` (bare `http(s)` URL) and
  `AL_VUELO_KOMGA_API_KEY` (read from the host secret manager into that
  process). Neither is a CLI flag; neither is printed or stored in artifacts.
- For writes only, the scoped grant `AL_VUELO_VAULT_WRITE=1` in that process.

## Modes

```sh
mise run al-vuelo:capture --check \
  --locator <locator.json> --audio <clip.opus> --works <works.json> \
  --vault <authorized-vault-root>

mise run al-vuelo:capture --dry-run \
  --locator <locator.json> --audio <clip.opus> --works <works.json> \
  --vault <authorized-vault-root>

AL_VUELO_VAULT_WRITE=1 mise run al-vuelo:capture --apply \
  --locator <locator.json> --audio <clip.opus> --works <works.json> \
  --vault <authorized-vault-root> --color idea
```

`--check` prints one line with `source_id`, locator digest, position and
tracking percentage after reading both Komga GETs. `--dry-run` prints the
planned snapshot, worksheet, note and manifest append, then
`dry-run: no files written`. Neither writes to the vault, starts ASR, or
opens a write endpoint. `--apply` stages the transcript in a system temp
directory, calls the existing transcriber and curator, creates one note in
`001 - captura/`, and appends one al-vuelo row to the curator's manifest.

`--color` accepts `importante`, `idea` (default) and `pregunta`, rendered as
`[!important]`, `[!idea]` and `[!question]` Obsidian callouts in the note
frontmatter/body. Derived ideas always carry `[!]` and remain pending human
review; they are never promoted to facts about the work.

## Output shape

The note contains:

- `origen: voz`, work title, author, `kind`, `chapter`, `page`, optional
  `fragment`, locator `sha256`, transcript digest, progress source and
  percentage;
- the timestamped transcript lines (`[HH:MM:SS]`) copied from the frozen
  source;
- a color callout plus an `Ideas derivadas [!]` section;
- `raw_ref` / `worksheet_ref` pointers back to evidence.

The curator's own routing stub remains in `001 - captura/` too; the al-vuelo
note is named `<date>-<slug>-al-vuelo.md` and is selected by `origen: voz`.

## Fail-closed signals

| Exit | Cause | What did not happen |
| --- | --- | --- |
| 2 | Bad locator/digest, unreadable registry, missing audio, missing absolute vault, missing env credential or missing write grant | No Komga call, no ASR, no vault write |
| 3 | `work_id` absent from the registry | No Komga call, no ASR, no vault write |
| 4 | Komga 4xx/5xx, bad JSON, endpoint disagreement, progress-source mismatch | No ASR, no vault write |
| 5 | Note already exists or write gate failure | No overwrite |
| 6 | Existing transcriber/curator failed | No note or manifest row |

Credential values are never included in stderr. A denied API key surfaces as
a status line such as `komga GET /api/v1/books/<id>/read-progress failed:
HTTP 401`.

## Testing without touching a real vault

`tests/scripts/test_al_vuelo_capture.py` uses a fresh `mktemp`-style directory
under the system temp root for the fake vault, fake works registry, fake audio
and injected WhisperModel module, plus a loopback fake Komga server with a
randomly generated key. The subprocess environment's `HOME` points at an
empty fake home, so a home-relative write would be visible and fails the
test. Run:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/scripts -p 'test_al_vuelo_capture.py' -v
bash tests/scripts/test-al-vuelo-surface.sh
```

No live cluster, kubeconfig, Komga instance, network egress or secret store is
used. The testing plan is `odd/al-vuelo-capture-bridge/testing-plan.md`.
