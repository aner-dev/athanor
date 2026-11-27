# VENDOR.md — tools/ocr-forgejo

Provenance: `https://git.evobug.com/Evobug/ocr-forgejo` (shallow clone
2026-11-27, HEAD `5b0cf5c`), itself pipeline glue over
`alibaba/open-code-review` (Apache-2.0). The glue is MIT-equivalent
community code; `ocr` is Apache-2.0. No license conflict for in-repo use.

## Taken verbatim

- `run-review.ts`, `post-review.ts` — driver + publisher. No athanor code
  changes needed: `FORGEJO_API_URL`/`FORGEJO_TOKEN`/`OCR_BOT_LOGIN`
  (`ocr-bot` matches our bot name), session, dedupe marker, `/ocr`
  retrigger and severity routing all arrive via env, which the workflow sets.
- `run-review.test.ts`, `post-review.test.ts`, `package.json`,
  `tsconfig.json` — offline suite (`bun test`, no network).

## Changed

- `Dockerfile`: `ARG OCR_VERSION` v1.8.8 → **v1.14.4** (tag verified
  `f73addb6`; checksum enforced at build, fail-closed). Registry/comments
  retargeted to `registry.athanor.local/athanor/ci/ocr-forgejo`. Build is a
  manual podman ceremony, not CI (homelab rule: no CI build job pushing
  with registry creds from a workflow).
- `workflow-template/ocr-review.athanor.yml`: rewritten for one repo, one
  model, semáforo env contract. The two-model matrix is deliberately not
  carried over (doubles every PR; violates the single-model pilot rule).

## Dropped (with reason)

- `.forgejo/workflows/build-image.yml` — assumed `ubuntu-latest` + docker
  login as `ocr-bot`; homelab builds images manually and pushes with
  `REGISTRY_USER/TOKEN`. Replaced by the ceremony note in the Dockerfile.
- `.forgejo/workflows/test.yml` — CI wrapper around `bun test`; the pilot
  runs the suite offline via podman (`oven/bun:1-alpine`, no install).
- `checkout` action pin / `container.image` tag form — homelab uses
  digest-pinned runner labels, never `container:` tags.

## Open (tracked in odd/tasks/ocr-signal-pilot.md)

- Go-endpoint session header (`x-opencode-session`) vs `extra_body`
  `session_id`: UNVERIFIED which Go honors; bake-off decides, workflow
  carries the knob (`OCR_LLM_EXTRA_HEADERS` passthrough exists in ocr).
- `tool_choice` beyond `auto` on Go hosts: UNVERIFIED; gate is
  `ocr llm test` before any real review.
