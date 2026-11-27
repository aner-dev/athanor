# RSS vocabulary, scouting and domain taxonomy

Status: Active. Base forgejo/main at branch creation (docs/rss-vocabulary).
Risk: none. Passive documentation and research only; no app manifests, secrets or live mutations.

## Specs

S1. "crea un vocabulary reference .md para RSS. quiza incluso deberia ir en ~/pkm."
S2. "en un sitio no voy a buscar nada esto tiene que ser un harness de punta a punta tirar un multi scout scouting research multi agentic scouting research para encontrar agentic skills de rss mini flocks etc"
S3. "Ahora mismo me gustaría que me crees una estructuración y segmentación entre diferentes tópicos que puedo inyectar en RSS. Es decir, además de política, ¿qué de más dominios debería incluir en RSS para informarme?"
S4. "Esos son algunos canales de política a los que medianamente confío y me gustar de data source en RSS. Pero no sé si RSS en realidad dependo de que el youtuber en sí tenga una integración de ello, no que RSS se puede inyectar sobre sus videos de YouTube."
S5. "Me gustaría ver noticias sobre economía y política global... para un experto en economía... buscar objetivamente los tópicos y dominios más relevantes de economía para mi RSS feedback a largo plazo."
S6. "Podemos crear interfaces desacopladen en RSS por dominio... me gustaría tener un modo o interface de anime y manga por ejemplo... ¿Te parece es posible? O requiere una capa de software engineering que no existe y por lo tanto debería ser una feature request, pull request o github issue hacia mini flux o algún otro sitio."
S7. "acuérdate que todo es config as code, eso es lo importante. And or through API. Así que prefiero darte mis preferencias humanas through high level language y que con ese prompt vos lo traduzcas en configuración mecánica de mini flocks."

## Tasks

T1 [x] S2-S5 — Run four parallel read-only scouts: destination conventions, Miniflux/RSS tooling, source feed availability, domain taxonomy; parent coordinator.
T2 [x] S1 — Create the RSS vocabulary reference in both chosen destinations: PKM primary and homelab guide; parent inline.
T3 [x] S3, S5, S7 — Produce the domain segmentation and config-as-code translation model in docs/research/rss-domain-taxonomy.md; parent inline.
T4 [x] S4, S6 — Explain YouTube feed reality and domain-separated interface options vs upstream feature requests in the guide and research doc; parent inline.
T5 [x] S1-S7 — Validate links/frontmatter, commit and push the documentation slice; parent inline.

## Log

L1 (user, verbatim): "crea un vocabulary reference .md para RSS. quiza incluso deberia ir en ~/pkm. 2: en un sitio no voy a buscar nada esto tiene que ser un harness de punta a punta tirar un multi scout scouting research multi agentic scouting research para encontrar agentic skills de rss mini flocks etc 3: Ahora mismo me gustaría que me crees una estructuración y segmentación entre diferentes tópicos que puedo inyectar en RSS. Es decir, además de política, ¿qué de más dominios debería incluir en RSS para informarme? 4: TOP DE IMPACTO https://www.youtube.com/@TOPDEIMPACTO https://posdata.digital/ https://www.youtube.com/@Caf%C3%A9Kyoto cafe kyoto (anarquismo). https://www.youtube.com/@RubenGisbert Esos son algunos canales de política a los que medianamente confío y me gustar de data source en RSS. Pero no sé si RSS en realidad dependo de que el youtuber en sí tenga una integración de ello, no que RSS se puede inyectar sobre sus videos de YouTube. Entonces, dándote un prompt más human language intent. Me gustaría ver noticias sobre economía y política global. Es decir, por ejemplo la reunión entre Trump, Xi Jinping y Putin hace algunos días. Sería un evento que del que me gustaría tener data. El tipo de eventos del que me gustaría tener en RSS. Y también la economía. Más que nada criptomonedas y los tópicos más relevantes. Para un experto en economía. Es decir, yo no lo soy, pero me gustaría informarme, como se informan los expertos y no necesariamente visionarios, pero sí gente con mucho conocimiento objetivo, crítico y virtuoso sobre el mundo económico. Y también no solo desde ese aspecto, sino desde el aspecto machine. Es decir, vos como inteligencia artificial busca objetivamente los tópicos y dominios más relevantes de economía para mi RSS feedback a largo plazo. 5: Podemos crear interfaces desacopladen en RSS por dominio, es decir, me gustaría que el principal y default al entrar en MiniFlux y o recibir algún web socket de RSS sea de política global y economía el approach que te mencioné antes, pero me gustaría tener un modo o interface de anime y manga por ejemplo. Entonces me meto ahí y ya si quiero, no necesariamente recibirla objetivamente en el mismo feed, pero si quiero, hay días donde me meto mi RSS de manga y me informo un poco. Y así ir segmentando por dominios y desacoplando. ¿Te parece es posible? O requiere una capa de software engineering que no existe y por lo tanto debería ser una feature request, pull request o github issue hacia mini flux o algún otro sitio."

L2 (destination decision): the human chose "Ambos (recomendado)" — PKM primary at `/home/aner/pkm/200 - memoria/SILO - programming/rss vocabulario.md` and homelab guide at `docs/guides/rss-vocabulary.md`.

L3 (scout evidence summary):
- PKM is an Obsidian vault; its current frontmatter contract is `200 - memoria/SILO - pkm/contrato de templates.md`; the correct silo is `programming`, linked from its MOC. Do not use `vocabulario personal` or the vault glossary.
- Homelab guide index is `docs/guides/README.md`; RSS/OPML concepts already have a partial seed in `docs/research/rss-reader-selection.md` (worktree `homelab.fix-miniflux-authelia-sso`) and the Miniflux SSO TIL.
- Miniflux official API: `POST /v1/feeds` with `feed_url` and optional `category_id`; `POST /v1/import` takes raw OPML XML; `GET /v1/export` exports OPML; categories support `hide_globally`; no native host-bound profiles/views or WebSocket feed push were found.
- YouTube first-party Atom endpoints currently work for the three named channels: TOP DE IMPACTO `UCmHv37aBniCJK0ihYmHDqAg`, Café Kyoto `UC7ah60G8vVmj4S1bF3D5JlA`, Rubén Gisbert `UCkHR9m-tscD3ojD7_viIfTA`. They are undocumented/de facto, recent-only and can transiently fail; alternatives are RSSHub, Piped/Invidious or a YouTube Data API poller.
- `posdata.digital` exposes no discovered RSS/Atom feed at probed paths; do not invent one.
- Anime/manga RSS is practical through Anime News Network and MyAnimeList news feeds; publisher coverage is inconsistent.

L4 (delivery): wrote `/home/aner/pkm/200 - memoria/SILO - programming/rss vocabulario.md` with the PKM frontmatter contract and linked it from `MOC programming.md`; wrote `docs/guides/rss-vocabulary.md` and indexed it in `docs/guides/README.md`; wrote `docs/research/rss-domain-taxonomy.md` and indexed it in `docs/research/INDEX.md`. No app manifests, secrets or live cluster state were changed.
