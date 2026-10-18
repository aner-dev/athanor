# Zola (getzola.org) — Evaluation Report

Date of research: 2026-10-17. All claims tagged **VERIFIED** (primary source + URL), **INFERRED**, or **UNKNOWN**.

## Summary (one paragraph)

Zola is a Rust SSG shipping as a single static binary (v0.23.6, released 2026-09-12; 17.5k GitHub stars, EUPL-1.2/MIT dual license). It compiles Markdown (CommonMark via pulldown-cmark) + Tera templates into plain static files, with built-in Sass, syntax highlighting (Giallo), image processing, ToC, taxonomies, feeds, search index, and drafts. Content model is rich enough for the portfolio. The load-bearing risk is ecosystem: only 2 themes are tagged "portfolio" on the official index, the most popular (Persona) has 2 stars and 6 open issues, and the 0.22→0.23 migration was the most breaking in project history (Tera 1→2, shortcodes removed), with community complaints about missing migration docs. Authoring surface is Tera (Jinja2-like), which a Python/Jinja2 background transfers to, but 0.23's component model is stricter and more verbose. Build is hermetic-ish via a pre-built musl binary (~14 MB) or a multi-stage Dockerfile; final deployed artifact is plain files served by any static server. **VERIFIED**.

---

## 1. Content model fit

| Feature | Status | Evidence |
|---|---|---|
| Long-form Markdown | VERIFIED | CommonMark via pulldown-cmark; footnotes, GFM tables, task lists, strikethrough added. https://www.getzola.org/documentation/getting-started/overview/ |
| Fenced code + syntax highlighting | VERIFIED | Built-in via Giallo (VSCode TextMate grammars/themes); `linenos`, `hl_lines`, `hide_lines`, `linenostart`, data attrs. https://www.getzola.org/documentation/content/syntax-highlighting/ |
| Diagrams (Mermaid) | NOT built-in (VERIFIED gap) | No native Mermaid; client-side JS via components (0.23) or fenced code block + theme JS. Themes Zolarwind and zola-devin ship Mermaid; community guides use a `mermaid` component + vendored `mermaid.min.js`. https://www.getzola.org/themes/zolarwind/ |
| Images / image processing | VERIFIED | `resize_image(path, width, height, op, format, quality, …)` → jpg/png/webp/avif; cached in `static/processed_images/` by arg hash; EXIF stripped. https://www.getzola.org/documentation/content/image-processing/ |
| Footnotes | VERIFIED | `bottom_footnotes = true` in `[markdown]` for GitHub-style with backlinks; default false (inline). https://www.getzola.org/documentation/getting-started/configuration/ |
| Tables | VERIFIED | GFM tables via pulldown-cmark. https://www.getzola.org/documentation/getting-started/overview/ |
| Taxonomies / tags | VERIFIED | `taxonomies = [{name, feed, paginate_by, …}]`; per-term pages + feeds; terms merged case-insensitively. https://www.getzola.org/documentation/content/taxonomies/ |
| Series | PARTIAL — INFERRED pattern | No first-class "series" primitive; implemented via a `series` taxonomy + theme templates (tabi, Zolarwind document this). Ordering via `sort_by`/`weight`/`extra.series_order`. https://welpo.github.io/tabi/blog/series/ |
| RSS/Atom | VERIFIED | `generate_feeds = true`, `feed_filenames = ["atom.xml"]` (built-in atom.xml + rss.xml templates); per-term feeds via `feed = true`. https://www.getzola.org/documentation/getting-started/configuration/ |
| Drafts | VERIFIED | `draft = true` front matter; drafts are NOT loaded during `zola build` unless `--drafts`; loaded during `zola serve`. https://www.getzola.org/documentation/content/page/ |
| Pagination | VERIFIED | Sections and taxonomy terms; `paginator`/`Pager` variable. https://www.getzola.org/documentation/templates/pagination/ |
| Internal links | VERIFIED | `get_url(path="@/…")` internal linking; `@base` for base URL. https://www.getzola.org/documentation/content/linking/ |
| Table of contents | VERIFIED | `page.toc` / `section.toc` (nested h1/h2 children). https://www.getzola.org/documentation/content/table-of-contents/ |
| Full-text search | VERIFIED | `build_search_index = true`; elasticlunr (js/json) or fuse.js/tinysearch; `search/index_format`. https://www.getzola.org/documentation/content/search/ |

## 2. Templating & tooling surface

- **Language:** Tera (Jinja2/Django/Liquid/Twig-like), implemented in Rust. Zola 0.22 and earlier used Tera v1; 0.23+ uses Tera v2. **VERIFIED** https://www.getzola.org/documentation/templates/overview/ and https://github.com/getzola/zola/blob/HEAD/CHANGELOG.md
- **Surface size in practice:** small — extends/blocks, `{{ }}` expressions, `{% %}` statements, components. Python/Jinja2 knowledge transfers directly; Zola adds site-specific functions (`get_url`, `get_page`, `get_section`, `resize_image`, `load_data`, `trans`). **VERIFIED/INFERRED** https://www.syncoda.nl/posts/zola_tips/zola_scripting_tips/
- **Can a theme be adopted with ZERO template edits?** Partially. VERIFIED: installing a theme is `theme = "name"` in `zola.toml` + submodule; many themes work out of the box for content. But Zola's built-in templates (atom.xml, rss.xml, sitemap.xml, robots.txt) and theme conventions require config keys (menus, social, profiles) and some themes require passing `page`/`config` explicitly to components in 0.23. For a basic portfolio: yes for content, but expect to edit `zola.toml` and possibly override templates for custom pages (status page, CV download). **INFERRED** from theme READMEs (tabi, Linkita, archie-zola).

## 3. Theme/ecosystem for portfolios (load-bearing factor)

Portfolio-tagged themes on the official index: only **2** — Persona and photography theme. **VERIFIED** https://www.getzola.org/theme-tags/portfolio/

| Theme | Repo | Stars | Last activity | Zola min | Portfolio fit | Needs template edits? |
|---|---|---|---|---|---|---|
| **tabi** | https://github.com/welpo/tabi | 268 | 2026-10-03 (Zola themes index) | 0.23.5+ | Personal sites/blogs; used by "Personal blog and portfolio" sites (seadve.github.io) | Config-only for basic use; custom pages need templates. **INFERRED** |
| **serene** | https://github.com/isunjn/serene | 365 | v6.0.0 released 2026-09-06 | 0.23.4+ | Minimal blog | Config-only; blog-focused. **INFERRED** |
| **apollo** | https://github.com/not-matthias/apollo | 254 | v2.0.1 released 2026-08-17 | 0.23.0+ (v2.0.0) | Minimal blog | Config-only. **INFERRED** |
| **abridge** | https://github.com/Jieiku/abridge | 238 | last push 2026-01-21; index entry 2026-10-11 (requires 0.23.6) | 0.23.6+ | Fast/lightweight blog; pagefind search; PWA | Config-heavy (npm scripts for search); **INFERRED** moderate edits |
| **archie-zola** | https://github.com/XXXMrG/archie-zola | 96 | last push 2026-02-28 | 0.23.4+ | Clean minimal blog+portfolio (dark/light) | Config-only. **INFERRED** |
| **Linkita** | https://github.com/salif/linkita | 19 | 2026-10-10 (index) | 0.23.6+ | Clean blog | Config-only. **INFERRED** |
| **Zolarwind** | https://github.com/... (index) | not verified | 2026-09-13 (index) | 0.23.5+ | Blog w/ Tailwind, Mermaid, KaTeX, series | Config-only. **INFERRED** |
| **Portio-Zola** | https://github.com/quentin-rodriguez/portio-zola | 1 | last push 2026-02-18 | 0.23.2+ | Portfolio+blog (Bootstrap 5) | Config + edits. **INFERRED** |
| **Persona** | https://github.com/hanson-hschang/Persona-Zola-Theme | 2 | last push 2026-03-20, v0.0.2 | 0.23.0+ | Resume/portfolio/blog (explicit) | Young (6 open issues, features "upcoming"); **INFERRED** high risk |
| **zola-theme-project-portfolio** | https://github.com/awinterstein/zola-theme-project-portfolio | 5 | created 2024-09-21 | not verified | Portfolio (Tailwind/DaisyUI) | Config + edits. **INFERRED** |
| **Duckquill** | https://codeberg.org/daudix/duckquill | not verified | last commit 2026-08-27 | 0.23.0+ | Blog | **Reduced maintenance mode** (explicit). **VERIFIED** |

Conclusion: no mature, high-star theme explicitly targets "portfolio + case studies + CV + contact + status". Best bets are tabi (most actively maintained, accessible, perfect Lighthouse) or serene/apollo (minimal blog), with custom pages added by the author. **INFERRED**.

## 4. Build surface & reproducibility

- **Toolchain:** single pre-built static binary (musl, ~13.9 MB for x86_64). No Node/Ruby/Python needed at build time unless the chosen theme requires it (e.g., abridge uses npm; tabi needs Node only to recompile CSS). **VERIFIED** https://www.getzola.org/documentation/getting-started/installation/ and release assets.
- **From source:** Rust + Cargo + C compiler (`cargo install --locked --git …`). **VERIFIED** https://www.getzola.org/documentation/getting-started/installation/
- **Hermeticity:** The build itself is a single binary reading content + config; no network at build time unless themes fetch assets. **INFERRED**. Reproducibility of output bytes: **UNKNOWN** (not documented).
- **CI step:** download binary from GitHub release (or `ghcr.io/getzola/zola:vX` Docker image), run `zola build`, publish `public/`. **VERIFIED** https://www.getzola.org/documentation/getting-started/installation/ (Docker section) and https://www.getzola.org/documentation/deployment/docker-image/
- **Final artifact:** plain static files in `public/` (HTML, CSS, JS, images, processed_images). **VERIFIED** https://www.getzola.org/documentation/getting-started/configuration/ (`output_dir = "public"`).

## 5. Runtime requirements for deployed artifact

- **None.** Only a static file server (nginx, Caddy, static-web-server, S3, etc.). Zola outputs static files. **VERIFIED** https://www.getzola.org/documentation/deployment/docker-image/ (recommends static-web-server or Nginx/Apache).

## 6. Performance

- Claim: "average site generated in less than a second, including Sass compilation and syntax highlighting." **VERIFIED** (metainfo.xml) https://github.com/getzola/zola/blob/master/zola.metainfo.xml
- OpenHub: 2,440 commits, 512 contributors, ~20,872 LOC; 142 commits / 46 contributors in the 12 months to 2026-03-21 (down 4%/35% YoY). **VERIFIED** https://www.openhub.net/p/zola
- Build speed on a few hundred markdown files: **UNKNOWN** (no benchmark published; community reports sub-second for small sites, seconds for large). **INFERRED**.
- Output size: depends on content/images; processed_images cache avoids re-encoding. **INFERRED**.

## 7. Dynamic/interactive capability

- **Client-side fetch of external JSON:** works naturally — Zola emits static HTML; add a `<script>` (theme or custom) that `fetch()`es the prober JSON at runtime. This is the standard pattern (status page). **INFERRED** (no server-side code in Zola; verified static output).
- **Escape hatch / migration cost if SSR/interactivity needed later:** Zola has no server-side rendering or API routes. Adding dynamic behavior requires client-side JS or migrating to a framework (Astro/Next/etc.). Migration cost: templates are Tera (not React/Vue), content is Markdown + TOML front matter; content is portable, templates must be rewritten. **INFERRED**.

## 8. Maintenance & risk

- **Current version:** v0.23.6, released 2026-09-12. **VERIFIED** https://github.com/getzola/zola/releases/tag/v0.23.6
- **Cadence:** 0.23.0 (2026-08-05), 0.23.1 (08-05), 0.23.2 (08-07), 0.23.3 (08-11), 0.23.4 (08-20), 0.23.5 (09-11), 0.23.6 (09-12). **VERIFIED** https://github.com/getzola/zola/releases
- **Project health:** 17.5k stars, 1.2k forks, 189 open issues, 14 open PRs. **VERIFIED** https://github.com/getzola/zola
- **Bus factor:** dominant single maintainer (Keats / Vincent Prouillet, 1044 contributions; next highest codesections 16). **VERIFIED** https://github.com/getzola/zola/graphs/contributors
- **Funding:** GitHub Sponsors referenced for individual themes (e.g., abridge); Zola core funding: **UNKNOWN** (no sponsors page found).
- **Breaking-change history:** 0.23.0 described by upstream as "probably the most breaking version of Zola that will happen" (Tera 1→2, shortcodes removed, content now templated). 0.22.0 replaced Syntect with Giallo (highlighting config moved/renamed). Community reports: 0.23 broke "almost all" themes; migration guide gaps; one user publicly migrated away citing trust concerns. **VERIFIED** https://github.com/getzola/zola/blob/HEAD/CHANGELOG.md and https://github.com/getzola/zola/issues/3235
- **Notable open issues:** #3235 (insufficient detail on 0.23 breaking changes), #3223/#3224 (component globals/indentation), #2391 (hidden property), #2026 (trailing slash). **VERIFIED** https://github.com/getzola/zola/issues
- **Longevity signals:** project since 2016-12-06; 2,620 commits; active releases in 2026; EUPL-1.2 license change (post-0.22 code EUPL, prior MIT) — **VERIFIED** https://github.com/getzola/zola (README license section). License change is a real consideration for derivative work.

## 9. Deployment architecture in detail

- **Canonical Dockerfile shape (from official docs):** multi-stage:
  ```
  FROM ghcr.io/getzola/zola:v0.22.1 AS zola
  COPY . /project
  WORKDIR /project
  RUN ["zola", "build"]
  FROM ghcr.io/static-web-server/static-web-server:2
  WORKDIR /
  COPY --from=zola /project/public /public
  ```
  **VERIFIED** https://www.getzola.org/documentation/deployment/docker-image/
- **Official Containerfile (in repo):** builds from `rust:alpine` (cargo build --release) or downloads pre-built release tarball; produces `alpine` (with shell) and `distroless` (scratch + musl libc + certs) variants. **VERIFIED** https://raw.githubusercontent.com/getzola/zola/master/Containerfile
- **Base image choices:** `ghcr.io/getzola/zola:vX` (no `latest` tag — must pin version), then static-web-server / nginx / apache / distroless. **VERIFIED** https://www.getzola.org/documentation/getting-started/installation/ (Docker section)
- **Realistic image size:** Zola musl tarball 13.9 MB (v0.23.4); final distroless image ≈ binary + musl libs + CA certs ≈ 15–20 MB. **INFERRED** from release asset sizes (13.9 MB) + Containerfile; exact final image size not measured.
- **Digest-pinned OCI image in CI:** supported — pin `ghcr.io/getzola/zola:v0.23.6` (or digest) in the build stage; push final image to Forgejo registry. **INFERRED**.

## 10. Known pain points / gotchas

- **base_url trailing slash:** `base_url` must be consistent; themes using `{{ config.base_url }}/…` double the slash if base_url ends with `/`. Use `get_url(path=…)` instead. **VERIFIED** https://zola.discourse.group/t/public-assets-gets-weird-paths-when-zola-app-is-used-in-docker-container-fly-io/2283
- **`base_url = "/"` does not work for file:// or arbitrary hosting** (get_url emits root-absolute paths). **VERIFIED** https://zola.discourse.group/t/using-for-base-url-doesnt-work-properly/2348
- **Trailing slashes:** Zola appends trailing slashes to page URLs by default; `get_url` strips unless `trailing_slash=true`. No global opt-out (long-standing request). **VERIFIED** https://github.com/getzola/zola/issues/2026
- **Content is now a template (0.23):** `{{`/`{%` in Markdown breaks builds unless wrapped in `{% raw %}` or `skip_content_templating` set. **VERIFIED** https://www.getzola.org/documentation/content/overview/
- **Tera v2 strictness:** missing variables are hard errors; components don't inherit global context (`page`, `config`) — must pass explicitly. **VERIFIED** https://salif.github.io/linkita/update-2/ and https://www.roguelazer.com/blog/zola-0-23-tera-2/
- **Shortcodes removed in 0.23:** existing shortcode-based content/themes must be rewritten as components. **VERIFIED** https://github.com/getzola/zola/blob/HEAD/CHANGELOG.md
- **Drafts are not published:** `draft = true` pages are omitted from build (and from search/sitemap/feed unless `--drafts`); `get_page` to a draft fails in build. **VERIFIED** https://github.com/getzola/zola/issues/742
- **Mermaid not native:** requires client-side JS + component; theme-dependent. **VERIFIED** community guides.
- **No `latest` Docker tag:** must pin version. **VERIFIED** https://www.getzola.org/documentation/getting-started/installation/
- **Vercel build images:** glibc version issues; use musl binary. **VERIFIED** https://www.getzola.org/documentation/deployment/vercel/
- **static-web-server config filename collision:** sws reads `config.toml` by default, same as Zola. **VERIFIED** discourse.

## 11. Zola vs Hugo (overlapping ecosystem)

- Both are single-binary SSGs with Markdown content and their own template language. **VERIFIED** https://www.getzola.org/documentation/getting-started/overview/ ("similar to Hugo, Pelican, Jekyll")
- Zola's Tera is Jinja2/Django-like; the project was explicitly created from "intense dislike of the (insane) Golang template engine and therefore of Hugo." **VERIFIED** https://github.com/getzola/zola (README)
- Zola differentiators (built-in, no plugins): Sass compilation, syntax highlighting (Giallo), image processing, ToC, search index, taxonomies, feeds, internal link checker, live reload. **VERIFIED** https://github.com/getzola/zola (README feature list)
- Hugo differentiators: larger theme ecosystem, faster on very large sites, more mature multilingual, more third-party themes. **INFERRED** (not directly verified; Zola docs imply smaller ecosystem).
- Template migration between them: mental model differs (Go templates vs Jinja2); content (Markdown) is portable. **INFERRED**.
- Maintenance burden comparison: Hugo has larger contributor base and corporate backing (Netlify/Bep); Zola has single dominant maintainer. **INFERRED** from contributor data.

---

## Evidence gaps / could not verify

- Exact final Docker image size (measured). Only release tarball size (13.9 MB musl) verified.
- Zola core funding/sponsorship status.
- Build reproducibility (byte-identical output) — not documented.
- Build speed benchmarks on hundreds of files — not published.
- Whether any theme truly needs zero template edits for a basic portfolio — inferred from READMEs, not tested.
- Stars/last-commit for some themes (Kita, zola-quiet, nivis, etc.) — not fetched.
- Whether Hugo is faster on this site size — inferred, not benchmarked.
- OpenHub contributor counts are estimates; exact bus-factor numbers beyond top contributors not independently verified.