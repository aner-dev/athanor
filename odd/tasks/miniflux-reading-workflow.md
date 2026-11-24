Status: Active
Lane: refine/miniflux-reading
Base: forgejo/main

## Specs

S1. "A veces quiero leer Linux, Updates, News y Cybersecurity News, o a veces solo anime y manga, o a veces solo política. Y a veces solo economía, aunque política y economía a veces pueden hacer bastante overlapping."
S2. "Creo que 1500 es demasiado. ¿No estaríamos haciendo algo mal? Ya que lo acabamos de iniciar hace 15 minutos. O todavía no estoy entendiendo bien. Ya que quizá entraría 20, 30 entradas por día. ¿Qué lógica tiene tener 1500 entradas?"
S3. "No requieren que pares el lane que querías abrir, abrirlo en paralelo y ejecutarlo con un subagente mientras vos como main orchestrator respondés estas preguntas y analizás y también crear otro World Tree con otro subagent en paralelo. No te pares vos innecesariamente para responderme a mí porque un subagente está ejecutando el lane."

## Tasks

T1 [x] S1-S3 — Add a hermetic unread-report script and documented triage workflow that explains 1,500 unread as initial feed-history backfill versus forward entries/day, without bulk mark-read or wipes; route: gentle-ai-worker; commit: see L5.
T2 [x] S1-S3 — Document category navigation, one-click category links and the politics/economics overlap rule under ADR-141; no duplicate feeds or new users; route: gentle-ai-worker; commit: see L5.
T3 [ ] S1-S3 — Parent gates, PR, review, merge and cleanup; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "2:Creo que 1500 es demasiado. ¿No estaríamos haciendo algo mal? Ya que lo acabamos de iniciar hace 15 minutos. O todavía no estoy entendiendo bien. Ya que quizá entraría 20, 30 entradas por día. ¿Qué lógica tiene tener 1500 entradas?"
L2 (user, verbatim): "También no veo categorías. Es decir, me gustaría crear categorías para con un clic leer las RCS filtradas. A veces quiero leer Linux, Updates, News y Cybersecurity News, o a veces solo anime y manga, o a veces solo política. Y a veces solo economía, aunque política y economía a veces pueden hacer bastante overlapping."
L3 (decision): this lane owns measurement and reading workflow only. It must not edit visual assets, user-settings YAML/JS/CSS, Miniflux workloads, DNS, credentials or live data. The parallel visual lane owns category colors/emojis.
L4 (working model): 1,500 unread after a fresh feed import is most plausibly initial backfill of feed-provided history, not 1,500 new entries in 15 minutes. Forward rate must be measured locally; no public RSS minutes/day average is defensible. No bulk mark-read, retention change or wipe is authorized.

L6 (pre-PR verification): parent checked worker commit `16cffb6c`; changed files are the unread reporter, its 12/12 fixtures suite, the reading-workflow guide, guide index row and this tracker. `shellcheck` and `git diff --check` PASS; no visual/user-settings/workload surfaces were touched. The visual-language guide index row was added here so the parallel visual lane does not collide on `docs/guides/README.md`.
L5 (worker evidence): T1 and T2 done after `bash tests/scripts/test-miniflux-unread-report.sh` → `RESULT: 12 passed, 0 failed` (exact stdout fields, three authorized GET endpoints, no write calls, no token/feed-URL-secret/feed-password leakage including under `bash -x`, 30d and 7d arithmetic, status-only HTTP error, `--check` ok/mismatch, invalid `--days`, missing key, help) and `shellcheck scripts/miniflux-unread-report.sh tests/scripts/test-miniflux-unread-report.sh` → exit 0. Files: `scripts/miniflux-unread-report.sh` (new), `tests/scripts/test-miniflux-unread-report.sh` (new), `docs/guides/miniflux-reading-workflow.md` (new), `docs/guides/README.md` (one index row), `odd/tasks/miniflux-reading-workflow.md` (T1/T2 + this entry). Commit: `feat(rss): add unread report and reading workflow` (this slice). No live services, credentials, feeds.yaml, visual assets, user-settings reconciler, workloads or DNS touched.
