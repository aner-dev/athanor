Status: Active
Lane: refine/miniflux-visual-language
Base: forgejo/main

## Specs

S1. "pero es demasiado monocromático todo es azul celestino así que meter unos contrastes diferentes rojos violetas amarillos dependiendo de las categorías hace un mapeo de colores diferentes según la funcionalidad o distinción de cada field no una lluvia de colores pero algo más de syntax highlighting así puedo detectar inconsciente y automáticamente con mi cerebro gracias al syntax highlighting and vintage la diferencia entre las fields configuration y demás"
S2. "también podemos meter o ya hay imágenes en las rcs entries que pued y informarme y también no puedes meter emojis a las categories al anime y manga política etc"
S3. "No requieren que pares el lane que querías abrir, abrirlo en paralelo y ejecutarlo con un subagente mientras vos como main orchestrator respondés estas preguntas y analizás y también crear otro World Tree con otro subagent en paralelo. No te pares vos innecesariamente para responderme a mí porque un subagente está ejecutando el lane."

## Tasks

T1 [ ] S1-S3 — Extend the sky-blue CSS and lightweight JS with a restrained functional/category color language, category emoji decoration and stronger distinction for code/config fields; keep assets small, DOM-safe and no external requests; route: gentle-ai-worker; commit: pending.
T2 [ ] S1-S3 — Verify whether Miniflux already displays feed images/media and document the boundary; update user-settings reconciler/tests only if required by asset changes; route: gentle-ai-worker; commit: pending.
T3 [ ] S1-S3 — Parent gates, PR, review, merge and cleanup; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "pero es demasiado monocromático todo es azul celestino así que meter unos contrastes diferentes rojos violetas amarillos dependiendo de las categorías hace un mapeo de colores diferentes según la funcionalidad o distinción de cada field no una lluvia de colores pero algo más de syntax highlighting así puedo detectar inconsciente y automáticamente con mi cerebro gracias al syntax highlighting and vintage la diferencia entre las fields configuration y demás y también podemos meter o ya hay imágenes en las rcs entries que pued y informarme y también no puedes meter emojis a las categories al anime y manga política etc"
L2 (decision): this lane owns visual assets, per-user settings reconciler and its tests only. It must not edit `apps/miniflux/config/feeds.yaml`, RSS tests, unread scripts, the reading-workflow guide, workloads, DNS, credentials or live data. Category color/emoji mapping must be done in client-side CSS/JS without renaming stored Miniflux categories.
L3 (design guard): restrained palette, not a rainbow. Map a small set of functions: security/advisories = red, politics/diplomacy = violet, macro/economics = yellow/amber, anime/manga = pink/green accent, cyber/tech = cyan; keep base sky-blue neutral. Preserve WCAG contrast, reduced motion and DOM-safe tokenizer behavior.

L4 (pre-PR verification): parent checked worker commit `25c507a5`; changed files are the CSS/JS assets, the visual-language guide, the user-settings fixtures test and this tracker. `node --check`, `shellcheck`, 18/18 hermetic tests and `git diff --check` PASS. Assets are CSS 3,979 B + JS 4,196 B = 8,175 B. No feeds, RSS tests, reading-workflow guide, README index, workload, DNS or credential surface was touched. The parallel reading lane owns the README index row.
