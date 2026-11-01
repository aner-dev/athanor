# `src/personal-site` — operator notes (ADR-074 lane)

Zola static site for `athanor.fyi` apex (odd task
`odd/tasks/personal-site.md`, P0). Decoupled from `src/portfolio-site/`:
recruiter door ≠ audience door; no shared templates beyond the exposure
mold (D3). EN+ES + RSS from day one (D4).

## Language / build / test

- Language: content in Markdown, templates in Tera (Zola 0.23).
- Build: `zola build` (expects `public/`). Zola **0.23.6** (same pin as
  portfolio-site; `Containerfile` copied from that mold).
- Image: `podman build --format oci -t <registry>/personal-site:<tag> .` from this directory (ADR-075: buildah via `podman build`, `Containerfile` not `Dockerfile`).
- Test: none (TDD off per plan — static site). Validation is `zola build`
  green + smoke 200s on `/`, `/es/`, feeds + og:* head tags on every route.

## Conventions

- Tera 0.23 is strict: missing variables are hard errors, components do not
  inherit global context — pass everything explicitly, keep templates minimal.
- No `{{` / `{%` inside Markdown bodies (content is templated in 0.23).
- Multilingual: translated pages use the `.es.md` suffix; nav links use
  `@/section/_index.md` (Zola resolves per-language).
- Feed author: every dated page sets `authors = ["Leandro Etcheverry"]`
  or the Atom feed renders `Unknown`.
- Videos policy: links only, zero third-party embeds (no cookies set here).
- No secrets, no course platform, no newsletter backend in this tree (G3-gated).
