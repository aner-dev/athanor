# PanSofía state pipeline — arr-stack as a state producer

Status: Active — 2026-11-20. Feature: `odd/tasks/pansofia-state-pipeline.md` (S1-S3, T4).
Scope: the repository SSOT for the decoupled watch-state → snapshot → PKM flow.
No secrets, no cluster objects, no vault write, no network fetch are part of this
document's authority. It restates the five-plane ownership model of
[`metadata-enrichment.md`](metadata-enrichment.md) for the host-plane arr-stack.

## 1. Direction of travel

The arr-stack is a **state producer only**. It owns P0 identity and a renewable
P1 cache for the local library; it never interprets, critiques, or stores
someone else's judgement about a work.

```
arr-stack (read-only state)
    -> snapshot (repo-local, text + manifest)
    -> host agent (normalize, diff, emit stub)
    -> PKM / index (human-owned notes and curated index)
```

The flow is **one-way**. The library never reads the vault, and **no reverse
channel exists**: no webhook, API, file watcher, importer, reconcile loop or
agent step writes snapshot state back into the arr-stack, the media library, or
the cluster. A stub in the PKM is a proposal for a human, never an instruction
to a producer. Discovery in the vault does not trigger a re-scan, a download, a
rename, or a metadata write in the library.

This is an operational flow on the **host plane**, not a Kubernetes workload:
no cluster service, no HTTPRoute, no CiliumNetworkPolicy, no PVC and no shared
credential is created or consumed by it. Live Jellyfin, when used at all, is
**optional and read-only**: an authenticated GET against a real instance is a
later, human-scoped moment; the default verification surface is a loopback fake
server plus checked-in fixtures.

## 2. The five planes and who may author them

| Plane | Content | Owner | Agents |
|---|---|---|---|
| **P0 identity** | the registry key (TMDB id, IMDb `tconst`, fallback Q-id) | the identity registry / arr-stack | may author candidates, never declare authority |
| **P1 derivable state** | watch dates, played flags, playback position, runtime, play count, derived ratios | the arr-stack's renewable cache | may author candidates and mark them derivable |
| **P2 rented reception** | scores, consensuses, awards, platform popularity | a third party; not owned | may reference with instrument and provenance, never treat as a criterion |
| **P3 human-only critique** | essays, reviews, scholarship, long-form judgement | the human in the vault | **never authored**; agents may note a stub/pointer |
| **P4 own reception** | the operator's rating, diary, marginalia | the human in the vault | **never authored**; agents may note a stub/pointer |

"May note a stub" means emitting an empty, labelled placeholder with the
`# verificacion` contract and a named source or a `[!]` gap. It does **not**
mean filling in a critique, a rating, a conclusion, or a claim that a human
agreed. An agent that writes P3 or P4 content has crossed the one-way boundary;
there is no grant that makes that routine.

## 3. Snapshot and manifest contract

A snapshot is text, not a database dump. Its derived state is carried in
`state.jsonl` and its provenance in `manifest.jsonl`; records are stable under
re-running the same transform.

Every provenance record in `manifest.jsonl` carries at least the four required fields below; the host-plane implementation also stamps `source` so a line is attributable to its producer:

```json
{"url": "https://example.invalid/items", "retrieved_at": "2026-11-20T00:00:00Z", "sha256": "<64 hex chars>", "source": "jellyfin", "transform_version": "v1"}
```

- `retrieved_at` is UTC ISO-8601; no local-time ambiguity.
- `sha256` is the digest of the captured bytes before transformation.
- `transform_version` is bumped whenever the normalization changes, so the same
  input under a different transform is a different provenance record, not a
  silent overwrite.
- A re-run with the same input and transform produces the **byte-identical**
  manifest line and snapshot. Order is deterministic (sorted keys, stable row
  order); no timestamp of the execution, hostname, PID or random id leaks into
  the output. A second run yields an **empty diff**.

### `watched_ratio` is derived

`watched_ratio` is **not** a field supplied by Jellyfin and not a human rating.
It is a derived P1 value labelled as such in the snapshot and in any stub that
mentions it, computed from the watch-state signal family `played`,
`playback_position`, `runtime` and `play_count`. This slice's transform computes
`playback_position_ticks / runtime_ticks` and records the concrete inputs in the
label; `played` and `play_count` remain watch-state signals of the same P1 cache
and may not be silently promoted to a judgement. The derivation inputs and the
transform version travel with the value. A missing or zero `runtime` is a
declared gap, never a guessed ratio; a derived value may be recomputed from the
same inputs at any time and discarded. It must never be promoted to P0, P3 or
P4, nor used as a proxy for appreciation.

## 4. Source registry: admission gate

Sources enter the local knowledge base through an **explicit allowlist**. The
default is deny. An entry states: identifier, URL or domain, access mode
(public dataset / export / curated list / API), coverage and era, the named gap
it closes, and live-or-degraded status. No entry with an undocumented access
mode or an unnamed gap is admitted. An unlisted source does not enter because
an agent judged it interesting (`metadata-enrichment.md` R7/R8).

Accepted sources:

| Source | Mode | Boundary |
|---|---|---|
| IMDb public datasets (`title.basics`, `title.ratings`) | timestamped public dump | provenance line with date + sha256; P2 thermometer only |
| TMDb exports | timestamped export | vendored P2 thermometer with provenance; P0 joins still come from the arr-stack's own identity keys, never from a vendored snapshot |
| punctual Letterboxd lists | manual, curated, no-login list capture | single list, date + sha256; never a bulk identity or rating source |
| Open Library | conditional | only behind an explicit operator allowlist entry; CC0 dumps/API, ISBN → OLID join |

Rejected sources, with no "research exception" by default:

| Source | Why rejected |
|---|---|
| full Letterboxd database snapshot | no public API for data analysis, ToS/rate-limit barrier, negative ROI; punctual lists are the only admissible form (`docs/research/cine-harness-decision.md` addendum, `docs/til/2026-11-18-letterboxd-snapshot-roi-negativo.md`) |
| Google Books | prohibited provider in the host-plane source gate (`docs/conventions/spoken-library-metadata-as-code.md` §3) |
| Goodreads, Amazon | consumer reception and commercial catalogue, not an admissible metadata authority; no API since 2020 for Goodreads |
| denied acquisition corpora | See XREF-008 in docs/research/external-research-index.md; no credential, mirror or network path may be wired to them |

A denylisted source is rejected **before** any fetch, not filtered after. The
deny rule is checked by tests against a fake server: a rejected URL never
produces a manifest line, a snapshot row or a stub pointer.

## 5. Bytes in git, bytes outside git

**Raw dumps stay outside git.** Downloaded archives, full exports and scraped
HTML live in an operator-local, git-ignored raw directory; only text
derivatives — normalized JSONL, `manifest.jsonl`, and Markdown stubs — enter
the repository. A derivative contains no embedded archive, no credential, no
cookie, no token and no live `Secret` data. This keeps `git diff` the review
surface for knowledge and keeps the arr-stack's media bytes untouched.

## 6. Stub contract and boundaries

The PKM note stub emitter writes to a repo-local staging directory only. It
never writes to `~/pkm` without a separate, scoped grant, and never claims a
live vault or live Jellyfin write ran. Its shape follows the vault's
`# verificacion` contract: a `[x]` entry with a named source, or a `[!]` entry
naming exactly what is missing. The staged Markdown carries `origen`,
`identidad`, `dedup` and `watch_status` frontmatter and leaves `[!]` lines for
P3 and P4. Stubs carry P0/P1 candidates and pointers; the human supplies P3/P4.
No bulk migration, no overwrite of existing notes, no vault path inside the stub,
and no implicit approval.

## 7. Verification surface

The deterministic checks are host-plane and offline: a loopback fake Jellyfin
server asserts the auth-header shape (an `Authorization` header with the
`MediaBrowser Token` prefix and the value read from `JELLYFIN_API_KEY` at run
time, never printed or persisted), registry allow/deny behaviour, manifest and
`sha256` determinism, the derived-ratio label, an empty second-run diff, and the
stub's `# verificacion` shape. The
plan in `odd/pansofia-state-pipeline/testing-plan.md` names the exact rows and
records the explicitly **not-run** live cases: a real Jellyfin read and any
write into the vault. Passing the offline rows is shape and host behaviour
evidence only; it is never an assertion that a live service or the vault was
touched.
