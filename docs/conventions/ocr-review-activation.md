# OCR Review Activation — the semáforo (convention)

**Status:** proposed. Binds the ocr pilot (see `odd/tasks/ocr-signal-pilot.md`);
promotion of any row to enforced behavior needs trial evidence + a plan-log entry.

## Why not every PR

This repo produces many PRs per agentic session against a 2-slot runner, and
one ocr review costs seconds-to-minutes of LLM time plus queue on the
2-slot runner, plus dozens of completions. A blanket per-PR review
collapses the queue and taxes every worktree for diffs that cannot benefit
(docs moves, lockfiles, version bumps). Doist measured the same failure at
4,500 reviews/mo ($10k/mo peak) and fixed it by classifying first: whole
classes skip, the rest get depth × model by class (−30% to $1.46/review).
Our default trigger set already skips per-push (`opened, synchronize,
reopened` only — no per-push, no `/ocr`) — the semáforo extends that
instinct to depth.

Position: GGA pre-commit stays the always-on cheap layer; ocr is the
expensive layer and must be aimed. Risk raises depth; nothing lowers it
below its floor.

## The three colors

| Color | Meaning | Trigger class | Depth |
|---|---|---|---|
| 🔴 ROJO | deep review, human must read it | touches auth / secrets / SOPS-ExternalSecret contract / `tofu/` / CNP-network-policy / `clusters/` / Flux structure — i.e. lane `disposable-full` plus the security-sensitive paths | full effort, severity routing to inline, human verdict required |
| 🟡 AMARILLO | light review, SIGNAL | app manifests, values, `instant`-lane diffs | one model, `--effort low`, summary acceptable |
| 🟢 VERDE | skip with stated reason | docs-only, tests-only, `mirrors/`, lockfiles, bot version bumps | no LLM call; marker `skipped: <class>` |

A 5-line CNP edit outranks a 400-line docs move: **risk class beats size.**
Size is a tiebreaker only.

## Dimensions (exactly three)

1. **Event/command** — `opened` / `synchronize` / `reopened` get the
   classified default; `review:deep` / `review:skip` labels recolor;
   `workflow_dispatch` is the manual path (no PR context → green).
   `/ocr` comment retrigger is DEAD on this Forgejo: `issue_comment:` in
   `on:` silently disables ALL event matching (L23, proven by bisect) —
   do not re-add it.
2. **Risk class from changed paths** — file list comes from the PR files
   API (exact; shallow single-ref checkouts cannot merge-base reliably),
   classified by `scripts/classify-ocr-review.sh`, emitted as a step
   output. Deliberately not `on.pull_request.paths:` (buggy/unverified on
   this Forgejo) and not a classifier service (Doist minus the service).
3. **Explicit label override** — `review:deep` / `review:skip` recolors any
   PR; labels are the only UI the author needs.

Schedule lane (nightly `ocr scan`) replaces per-PR depth for green classes
rather than adding to it — verify `schedule` support on this Forgejo first
(UNVERIFIED at write time).

## Forgejo implementability notes (verified this pass)

- `ready_for_review` is **not** in Forgejo's documented PR event types — the
  template triggers on it anyway; treat as plausibly inert until observed.
- No GitHub-style drafts; WIP title prefixes have known merge holes — do not
  gate depth on draft state.
- `renovate-bot` exclusion is the in-repo precedent for author-class skips.
- Keep the two-model matrix out of the default path (it doubles every PR);
  deep lane only, and only after the bake-off names models worth paying for.
- Promotion rule (from lanes doctrine): no gate is weakened to make a small
  diff pass. A red default with a green override path is correct; a green
  default with silent skips is not — every skip carries its class marker.
