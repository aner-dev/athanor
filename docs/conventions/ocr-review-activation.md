# OCR Review Activation — the semáforo (convention)

**Status:** proposed. Binds the ocr pilot (see `odd/tasks/ocr-signal-pilot.md`);
promotion of any row to enforced behavior needs trial evidence + a plan-log entry.

## Why not every PR

This repo produces many PRs per agentic session against a 2-slot runner, and
one ocr review costs 5–30 minutes wall-clock plus dozens of completions. A
blanket per-PR review collapses the queue and taxes every worktree for diffs
that cannot benefit (docs moves, lockfiles, version bumps). Doist measured
the same failure at 4,500 reviews/mo ($10k/mo peak) and fixed it by
classifying first: whole classes skip, the rest get depth × model by class
(−30% to $1.46/review). Our default trigger set already skips per-push
(`opened, reopened, ready_for_review` + `/ocr` only) — the semáforo extends
that instinct to depth.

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

1. **Event/command** — `opened` gets the classified default; `/ocr` forces
   light on any PR; `/ocr full` forces deep (extends the existing retrigger
   parser, already bypasses dedupe — the human override, no new infra).
2. **Risk class from changed paths** — computed in-step via
   `git diff --name-only origin/$BASE...$HEAD` + a `case` on prefixes,
   emitted as a step output. Deliberately not `on.pull_request.paths:`
   (buggy/unverified on this Forgejo) and not a classifier service (Doist
   minus the service).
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
