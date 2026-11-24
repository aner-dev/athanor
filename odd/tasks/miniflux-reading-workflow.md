Status: Active
Lane: refine/miniflux-reading
Base: forgejo/main

## Specs

S1. "A veces quiero leer Linux, Updates, News y Cybersecurity News, o a veces solo anime y manga, o a veces solo política. Y a veces solo economía, aunque política y economía a veces pueden hacer bastante overlapping."
S2. "Creo que 1500 es demasiado. ¿No estaríamos haciendo algo mal? Ya que lo acabamos de iniciar hace 15 minutos. O todavía no estoy entendiendo bien. Ya que quizá entraría 20, 30 entradas por día. ¿Qué lógica tiene tener 1500 entradas?"
S3. "No requieren que pares el lane que querías abrir, abrirlo en paralelo y ejecutarlo con un subagente mientras vos como main orchestrator respondés estas preguntas y analizás y también crear otro World Tree con otro subagent en paralelo. No te pares vos innecesariamente para responderme a mí porque un subagente está ejecutando el lane."

## Tasks

T1 [ ] S1-S3 — Add a hermetic unread-report script and documented triage workflow that explains 1,500 unread as initial feed-history backfill versus forward entries/day, without bulk mark-read or wipes; route: gentle-ai-worker; commit: pending.
T2 [ ] S1-S3 — Document category navigation, one-click category links and the politics/economics overlap rule under ADR-141; no duplicate feeds or new users; route: gentle-ai-worker; commit: pending.
T3 [ ] S1-S3 — Parent gates, PR, review, merge and cleanup; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "2:Creo que 1500 es demasiado. ¿No estaríamos haciendo algo mal? Ya que lo acabamos de iniciar hace 15 minutos. O todavía no estoy entendiendo bien. Ya que quizá entraría 20, 30 entradas por día. ¿Qué lógica tiene tener 1500 entradas?"
L2 (user, verbatim): "También no veo categorías. Es decir, me gustaría crear categorías para con un clic leer las RCS filtradas. A veces quiero leer Linux, Updates, News y Cybersecurity News, o a veces solo anime y manga, o a veces solo política. Y a veces solo economía, aunque política y economía a veces pueden hacer bastante overlapping."
L3 (decision): this lane owns measurement and reading workflow only. It must not edit visual assets, user-settings YAML/JS/CSS, Miniflux workloads, DNS, credentials or live data. The parallel visual lane owns category colors/emojis.
L4 (working model): 1,500 unread after a fresh feed import is most plausibly initial backfill of feed-provided history, not 1,500 new entries in 15 minutes. Forward rate must be measured locally; no public RSS minutes/day average is defensible. No bulk mark-read, retention change or wipe is authorized.
