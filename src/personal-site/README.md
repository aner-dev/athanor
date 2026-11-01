# personal-site — creator hub at `athanor.fyi` (apex)

Decoupled Zola static site: hero, Start-Here, writing index, video shelf
(links-only), course-waitlist stub. EN+ES from day one, RSS per language.

- Serves: `https://athanor.fyi` (+ `/es/` mirror) via external-gateway
  (see `apps/personal-site/`); portfolio stays untouched at
  `portfolio.athanor.fyi`.
- Build: `zola build` (0.23.6). Serve: static (`SERVER_PORT=8080`,
  USER 65532:65532 — see `Containerfile`).
- Resources: static file server, Nano tier (50m/64Mi req, 100m/128Mi lim).
- No dashboard (static, no `/metrics` — declared absence), logs to stdout,
  no traces (no app SDK).
