# OCR UI & Visual Feedback — what exists, what we use (2026-11-28)

## Correction to earlier analysis

`ocr` DOES ship visual surfaces. Earlier claim "CLI only, no UI" was wrong:
the output was correct for the *Forgejo integration shape*, not for the tool.

### Surface inventory (upstream evidence)

| Surface | What it is | Fit for homelab |
|---|---|---|
| `ocr viewer` | Local HTTP server + browser UI (default `localhost:5483`) over JSONL sessions: per-repo`/session` views, severity/category filter chips, Fixed/Ignored marks in localStorage | **Yes — the only real visual feedback surface**, workstation-local, no cluster |
| `ocr session export` | Self-contained HTML, `file://`, no network | **Yes** — shareable per-review artifact, no service |
| IDE extensions | IntelliJ tool window (JCEF) + VS Code extension with comment cards, inline panels, apply/dismiss | Optional — per-dev, outside cluster lane |
| TUI | `ocr config provider/model` interactive only (config, not review) | No value here |
| Host PR UI | GitHub/GitLab/Forgejo render the posted review via their own API | **Already active** — Forgejo PR #1068 showed the ocr-bot review |

Screenshots in vendor docs are host-PR comments (platform-rendered), not an
OCR dashboard. Report formats: `text|json|sarif` — no `html` report flag;
HTML comes only from `session export`. Use `--format json --audience agent`
for machines; the viewer is for humans (docs say so explicitly).

## The "M variable" — decision

`OCR_ROUTE_SEVERITY_BELOW` (and `OCR_ROUTE_CATEGORIES`) route findings from
inline to summary, **fail-open** — nothing is dropped:

- severity enum: `critical, high, medium, low`; `medium` routes medium + low.
- category enum: `bug, security, performance, maintainability, test, style, documentation, other`.
- empty/unknown value → routing disabled (all inline); unknown severities are
  never routed; combining severity + category routes on either condition.
- Routing is a **posting-layer concern**, not an `ocr` CLI flag; the glue reads
  it from env. It changes the checkpoint fingerprint, so toggling it
  invalidates a cached range.

**Decision: set `OCR_ROUTE_SEVERITY_BELOW=low` now.** Rationale: in our
agentic PR bursts, critical/high need inline visibility in Forgejo; low-value
findings belong in the sticky summary so they do not flood the diff. This is
a review-depth choice, not a gate change. `OCR_ROUTE_CATEGORIES` stays unset
(initially) — category routing is a second tuning knob once we have N>=10
datapoints showing which categories are noisy.

## What the human sees, end-to-end

1. **Forgejo PR** — ocr-bot review: inline comments for critical/medium/high,
   summary for low (after the routing change). Severity/category tags in text.
2. **Workstation viewer** — `ocr viewer` serves the local sessions DB at
   `localhost:5483`; filter chips by severity/category; Fixed/Ignored marks.
   This is the "cybersecurity feedback panel" — local, no cluster workload.
3. **Per-review HTML** — `ocr session export` → `file://` artifact for sharing
   or attaching to docs, no network.
4. **Agent view** — this skill (below) + `--format json --audience agent` for
   programmatic consumers.

## Plan — UI/visual integration (all outlines, only #1 authorized now)

1. **NOW (in pilot slice):** add `OCR_ROUTE_SEVERITY_BELOW: low` to the
   workflow env; verify via a red-class review that inline vs summary counts
   differ and no finding is dropped (fail-open proof).
2. **NEXT (separate slice):** document the viewer/export workflow for the
   operator (`docs/guides/ocr-visual-feedback.md`) — commands only, no service.
3. **OPTIONAL (needs human decision):** IDE extensions for per-dev use; never
   a cluster workload.
4. **NOT planned:** an aggregated cybersecurity dashboard. ocr does not ship
   one; building it means own index + storage + UI — explicitly rejected in
   the demand/shape analysis.

## How agents detect the lane after merge

- The workflow file + `ocr-bot` review marker `<!-- open-code-review ... -->`
  are the observable proof in Forgejo.
- The agentic skill below is the discovery entry point: name, trigger,
  commands, and "do not run remote/destructive ops" boundary.
- `mise run gga:check` stays the commit-time layer; nothing here changes it.
