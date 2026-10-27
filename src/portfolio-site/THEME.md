# Theme decision (T3)

**Selected: custom minimal templates (no third-party theme vendored).**

One-line rationale: none of the evaluated shortlist (`tabi` / `serene` / `apollo`,
`docs/research/zola-evaluation.md` §3) targets portfolio + case-studies + CV +
status routes without heavy overrides — all three are minimal blogs — so the
skeleton ships dependency-free custom templates (zero network at build, green
under Zola 0.23's strict Tera), with `tabi` kept as the reference if T9 adopts a
theme for the writing/blog surface.

Notes:

- Installing any shortlist theme later is `theme = "<name>"` in `config.toml` +
  config keys; content (Markdown + TOML front matter) stays portable either way.
- 0.23 gotchas respected here: no `{{`/`{%` in Markdown bodies, no shortcodes,
  no reliance on component global-context inheritance (evaluation §10).
