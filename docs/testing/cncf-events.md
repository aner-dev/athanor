# CNCF event standards (external vocabulary, reference only)

Terms here are NOT local canonical terms — the SSOT stays
`docs/conventions/ubiquitous-language.md`. This file points outward so the
glossary never duplicates external definitions (and stays small). Status as
verified 2026-11-05 against primary sources.

## CloudEvents v1.0 — envelope (adopted as reference)

CNCF graduated (Jan 2024). A vendor-neutral **envelope** for event data:
standard attributes (`id`, `source`, `type`, `time`, …) + an opaque `data`
payload. Content-agnostic — it says nothing about CI.
Spec: <https://github.com/cloudevents/spec/blob/v1.0/spec.md>

## CDEvents v0.5 — event vocabulary (tracked, not implemented)

CDF incubating project. Standard **vocabulary + JSON schemas** for CI/CD
events (`pipelineRun` / `taskRun` / `testRun` started+finished, `artifact`
packaged+published, `deployment`, `environment`, `service`…), transported
**as** CloudEvents. Pre-1.0; its own docs call the vocabulary early-stage
and unstable — align outward claims, never quote it as settled law.
Docs: <https://cdevents.dev/docs/> · Spec: <https://github.com/cdevents/spec>

## CDF SIG-Interoperability — ARCHIVED, deprecated as source

Verified archived 2026-11-05 via the repo README itself
(`github.com/cdfoundation/sig-interoperability`: "Archived … conversation
continues at CDEvents"). Its `tools-terminology.md` catalog was useful
descriptive evidence (CI vocabulary is aspirational, not normative) but it
is a frozen artifact now. Successor: the
[CDEvents project](https://cdevents.dev) and its
[implementation working group](https://github.com/cdevents/implementation-wg).
Do not cite the SIG as a living authority.

## What athanor adopts (level i only)

- **Conceptual alignment:** reference the above vocabulary in docs; keep
  local terms (`ci-pipeline`, `gate`/`signal`/`planned`,
  `validation`/`testing`) as the normative set.
- **Emitter (jobs emit CDEvents):** PARKED — no consumer exists yet, and
  telemetry without a consumer is noise. Rationalization + ODD planning
  belong to a future `feat/ci-cncf-standards`-shaped track (name TBD by the
  operator), not this slice. See `odd/tasks/testing.md` L3–L5.
