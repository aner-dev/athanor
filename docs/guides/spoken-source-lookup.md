# Read-only spoken-source lookup

`scripts/spoken-source-lookup.py` is the phase-1 retrieval surface for the
spoken-source curation pipeline. It searches three vault subtrees only:

- `anexos/fuentes-audio/` — frozen ASR source snapshots (raw evidence);
- `001 - captura/` — capture notes and snippet worksheets (derived evidence);
- `200 - memoria/SILO - */**/*.md` — curated atomic notes under each SILO
  (flat notes and notes in nested folders; the point of the curation layer).

It is a host-side lexical reader: no Qdrant, embeddings, network calls,
credentials, vault writes, ABS or cluster access. It never modifies a file.

## Usage

```sh
python3 scripts/spoken-source-lookup.py \
  --vault /home/aner/pkm \
  --query 'memoria episódica' \
  --scope all \
  --limit 10 \
  --format text
```

Options:

| Option | Meaning |
| --- | --- |
| `--vault DIR` | Vault root (required). |
| `--query TEXT` | Query text (required; whitespace-only is rejected). |
| `--source-id ID` | Restrict to one source identity. |
| `--scope snapshot\|worksheet\|capture\|atomic\|all` | Surface to search; default `all` (all four surfaces). |
| `--limit N` | Positive integer; default `20`. |
| `--format text\|json` | Output shape; default `text`. |

Bad arguments, a missing vault directory or an empty query print one
`error: ...` line on stderr and exit `2`. Success prints only to stdout and
exits `0`.

### Surfaces

`atomic` is any `.md` file under a `200 - memoria/SILO - *` directory,
including nested folders; files elsewhere under `200 - memoria/` are ignored.
An atomic note keeps the `atomic` surface even if its path or frontmatter also
looks like a worksheet.

`snapshot` is any `.md`/`.markdown`/`.txt` file under `anexos/fuentes-audio/`.
A file under `anexos/fuentes-audio/` or `001 - captura/` is `worksheet` when
its path contains `worksheet` or `snippet`, or its frontmatter `type`/`kind` is
one of `worksheet`, `snippet`, `extracto`, `literature`, `evergreen`, `atomic`
or `atomica`. Everything else under `001 - captura/` is `capture`. The
`manifest.jsonl` provenance file is read for identity but is not searched.

`--source-id` matches a file when its stem, a frontmatter `source_id`, `id`,
`identidad` or `source` value, or its `manifest.jsonl` record equals the
requested id exactly. This applies to atomic notes through their frontmatter
`source_id` (or an equivalent existing key); declared atomic frontmatter is
authoritative, so an atomic note from another source is excluded even when its
filename matches the requested id. Unknown ids simply return no results.

### Ranking and output

Matching is case-insensitive and deterministic:

1. `exact` — the whole query phrase occurs on the line;
2. `all` — every query term occurs on the line;
3. `any` — at least one query term occurs.

Ties are broken by surface in this order: `atomic`, `worksheet`, `capture`,
raw `snapshot`. Within a surface, curated frontmatter/path is preferred, then
path and line number. A
leading `[HH:MM:SS]` is extracted as the citation timestamp and removed from
the excerpt; other brackets are not timestamps. Excerpts are whitespace-
normalised and capped at 160 characters.

Text output is one header plus one line per hit:

```text
results: 1
anexos/fuentes-audio/<source-slug>.md:42: [00:07:19] [exact] [snapshot] ejemplo de resultado
```

`-` appears where no leading timestamp exists. JSON output is an indented
object with keys `query`, `scope`, `source_id`, `limit`, `count`, `results`;
each result has `path`, `line`, `timestamp` (`null` when absent), `rank`,
`scope` and `excerpt`. Paths are POSIX-style and relative to `--vault`.

Files under `pkm-privado/`, `.git/`, `.obsidian/`, binary files, symlinks and
files larger than 5 MB are never searched.

## Citing timestamps

Cite the source snapshot, not the derived note, when a claim needs
verification:

> “…cita textual del episodio…”
> — `anexos/fuentes-audio/<source-slug>.md`, `[00:07:19]`

Only a marker that begins the line counts as a timestamp; a bracket in the
middle of a line is not a citation. Use the quote plus path/time so a human
can replay the exact passage. Do not paste a whole transcript into an answer.

## Why no vector database in phase 1

A 7.5-hour audiobook produces roughly 0.46 MB of transcript at current local
ASR settings — small enough for direct lexical lookup. The existing RAG
readiness gate is `NOT-READY`, and the recorded threshold is 10× corpus growth
or measured fuzzy-miss pain before embeddings are reconsidered. Qdrant would
add a workload, PVC, chart pinning, network policy and duplicate bytes with no
measured hit-rate gain. Engram's Markdown export is useful for curated
observations but is not a long-transcript QA engine. See
[`docs/research/spoken-source-curation-retrieval.md`](../research/spoken-source-curation-retrieval.md).

## Boundary

Lookup returns **evidence, not curated judgement**. A hit is a pointer into
source material, a derived worksheet or an atomic note. It does not make a
claim true, does not promote ASR into doctrine, and does not replace the
human-owned decision about what enters an atomic note. Search curated atomics
first, then worksheets and capture notes, verify against a timestamped
snapshot when needed, and cite the source path.
