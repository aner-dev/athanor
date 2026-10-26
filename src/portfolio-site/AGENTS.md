# `src/portfolio-site` — operator notes (ADR-074 lane)

Zola static site skeleton for `portfolio.athanor.fyi` (odd task
`odd/tasks/portfolio-site.md`, T3). Scaffolding only: structure + templates for
the frozen route map (`docs/portfolio/content-spec.md` §1). No personal copy —
placeholders are marked `TODO-T9`.

## Language / build / test

- Language: content in Markdown, templates in Tera (Zola 0.23).
- Build: `zola build` (expects `public/`). Zola **0.23.6**, musl tarball
  `sha256:7d77a4220a4f699cba2fc0e0c7859f780e887e269159ad4fab90e11ea16c906f`.
- Image: `podman build --format oci -t <registry>/portfolio-site:<tag> .` from this directory (ADR-075: buildah via `podman build`, `Containerfile` not `Dockerfile`).
- Test: none in T3 (TDD off for T3 per plan). Validation is `zola build` green +
  image build; link check + Lighthouse 100 land in T9 (content-spec §8).

## Conventions

- Tera 0.23 is strict: missing variables are hard errors, components do not
  inherit global context — pass everything explicitly, keep templates minimal.
- No `{{` / `{%` inside Markdown bodies (content is templated in 0.23).
- Frozen routes: adding/renaming a route needs a T2 amendment first
  (content-spec §1 freeze note).
- Never quote stale L8 corpus counts; proof numbers are live-counted at build
  (content-spec §0). No secrets, no CV content, no contact address in this tree.
