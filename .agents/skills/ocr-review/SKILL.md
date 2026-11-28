---
name: ocr-review
description: "Run Alibaba OpenCodeReview against a diff or PR, read its findings, and surface severity/category feedback. Use when asked for an ocr/code-review run, to inspect ocr findings, to open the viewer, or to export a review. Read-only by default: report findings, never post reviews or mutate code unless explicitly asked."
license: Apache-2.0
metadata:
  author: "gentleman-programming"
  version: "1.0"
---

# OpenCodeReview (ocr) — agent interface

## Activation contract

- Use for: `ocr review`, `ocr scan`, reading past sessions, opening the visual
  viewer, exporting a review to HTML, or interpreting a review posted by
  `ocr-bot` on a Forgejo PR.
- **Read-only default.** Never post a review, label a PR, push, or edit code
  from this skill. Report findings; the human decides fixes.
- Boundaries: `.agents/skills/operation-scope` if active; no cloud-key reads,
  no secret values in chat. THIS REPO IS NOT AN OCR CLIENT BY DEFAULT — the
  cluster job is the client; you only read its output locally.

## Where the evidence lives (homelab 2026-11-28)

- Feature doc: `odd/tasks/ocr-signal-pilot.md` (read to `## Log`, the Log is
  authoritative for which fixes are on main).
- Convention: `docs/conventions/ocr-review-activation.md` (semaforo) and
  `docs/conventions/ocr-ui-visual-feedback.md` (UI surfaces + routing).
- CI: `.forgejo/workflows/ocr-review.yml` — SIGNAL job, ocr-bot marker
  `<!-- open-code-review model="..." -->` in posted reviews.
- Config (job image, provider-scoped): `tools/ocr-forgejo/run-review.ts`
  function `configureOcr` — `provider=job-gateway` + `custom_providers`.
  Do not revert to flat `llm.url` (it 404s `/v1/messages` on ocr 1.14+).

## Commands (workstation; OCR_LLM_* only if a local invocation is authorized)

- `ocr viewer` — local web UI, `localhost:5483`, sessions under
  `~/.opencodereview/sessions/`; severity/category chips, Fixed/Ignored marks.
- `ocr session list|show|comments|compare --json` — machine-readable output.
- `ocr session export <session-id>` — self-contained HTML (`file://`).
- `ocr review --format json --audience agent --from <base> --to <head>` —
  programmatic run (needs a configured provider; in homelab, prefer reading
  the CI-posted review instead of spending local tokens).
- `ocr review --preview --from <base> --to <head>` — file selection only,
  zero LLM calls; safe default when asked "what would ocr review?".

## Reading a review (severity/category contract)

Severity: `critical, high, medium, low`. Category: `bug, security,
performance, maintainability, test, style, documentation, other`.
Routing env `OCR_ROUTE_SEVERITY_BELOW=low` sends low (and below) to the PR
summary; critical/high/medium stay inline. Fail-open: no finding is dropped.
Never claim "no findings" without reading BOTH the inline comments and the
summary section of the ocr-bot review.

## Verification / anti-patterns

- GitHub/GitLab UI screenshots are platform-rendered comments, not an OCR UI.
  The real visual surfaces are `ocr viewer`, `session export`, IDE extensions.
- `gt pr checks` misattributes ocr rows to pr-gate run URLs: verify with
  `fj-ex actions jobs --run-index N` (job NAME is ground truth) and server logs.
- Forgejo `issue_comment` in `on:` silently blocks all PR events on 17.0.1 —
  if a run never appears, check the trigger block before debugging the model.
- A 0-token/0-second failure is config/egress, never model quality. The
  in-job `ocr llm test` is the oracle: it proves connection + tool-call
  round trip separately from the review config.

## Explaining to the human

- When asked what ocr is, how it changes the workflow, or what to do with
  a review: answer from `docs/guides/ocr-human-guide.md` (Spanish,
  operator voice), not from this skill. Quote its numbers, never invent them.
- The human owns actionability verdicts (P) and the 90d rotation: never
  decide those for them; record their verdict verbatim in the pilot log.
