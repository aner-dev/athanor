# Games input, launch and PKM plane
Branch: `feat/arr-stack-videogames`; implementation slices live in the existing `feat/sdrl-emu-as-code` worktree and the current design lane. Delivery strategy: `ask-on-risk`. Runners: `bash scripts/check-doc-links.sh`, `python3 -m unittest discover -s tests/scripts -v`, plus the per-task probe named below. Documentation is a deliverable of every task, never an afterthought.

## Specs

S1 — “Tengo un joystick de ps 2 y tengo un adaptador USB para el show de PS2. Entonces meto el USB plug into my gabinete, mi PC, puerto USB de mi PC, y enchufo plug ese joystick en ese USB. Así ya lo tengo conectado. Y eso también lo voy a hacer con un joystick de play 4. Y también ese joysti de play 4 tiene Bluetooth.”
Acceptance: the host probe records the PS2 adapter and the DS4 (USB and Bluetooth) as data: VID/PID, `evdev`/`hidraw` node, and the exact command that produced the observation. No market-wide engine survey; no driver invention where evidence is missing.

S2 — “no quiero lidiar con UIs click configurations que son muy liosas. Y al menos tener la opción de hacerlo through API y o config as code idealmente.”
Acceptance: every input/launcher change is a declarative profile or manifest applied by a script with `--check` drift detection and readback. No manual UI step is required to reproduce configuration. The spec is the review surface (`docs/conventions/runtime-settings-as-code.md:17,25,29,33`).

S3 — “voy a jugar GameCube y PS1 y PS2. Y PS3. Solo que las PC versions. Es decir, voy a jugar juegos de PlayStation 4 y PlayStation 3 en su PC version.”
Acceptance: engine scope is exactly DuckStation, PCSX2 and Dolphin for retro, plus PC builds via Proton/umu for PS3/PS4 titles. PS3/PS4 emulation is not planned: RPCS3 and shadPS4 are explicitly excluded by current doctrine (`.agents/skills/arr-games/SKILL.md:39-40`). PC builds do not touch the DAT lane (`arr-stack-acquisition-classes.md:21,25`).

S4 — “racionalizemos eso y planeemoslo directaemnte relacionandolo con el approach de 'pansofía'. Podemos? que requeriría?”
Acceptance: the five tasks keep the dependency chain `hardware probe → config-as-code profiles → real save proof → PC launcher manifest → PKM bridge`, but authoring, documentation and synthetic fixtures may proceed while hardware measurement is unavailable; every task names the PanSofía invariant it serves: admission question, library-never-reads-vault, irreplaceable lifecycle, domain/MOC graph, or reading/storage cost.

S5 — “exactamente, converti esto en ODD con esas 5 tareas pendientes, y que hagam mucho enfasis en la documentacion!”
Acceptance: exactly five pending tasks; each task has a named documentation deliverable and a scoped `check-doc-links` proof. The feature document itself is committed before any source write. Docs are reviewed as the interface of the system.

S6 — Documentation contract: for every task, the docs must say what changed, what command verifies it, what remains synthetic, and what is explicitly out of scope. Cross-worktree paths use the `upstream:` escape and paths not yet created use `upstream:planned/`; canonical terms stay in `docs/conventions/ubiquitous-language.md`; no second glossary and no UI-click instructions.

## Tasks

- T1 (S1,S2,S5,S6) — DONE for authoring. Read-only probe, deterministic TOML map template with all `unmeasured` placeholders, 31-case synthetic sysfs suite and Spanish operating guide. Real VID/PID, nodes, bus/driver and `observation = "host"` remain pending until the operator connects the hardware. Commit: `17b8eea6f`.
- T2 (S1,S2,S3,S6) — DONE for authoring. DuckStation input placeholders plus PCSX2/Dolphin profiles, `home_config_dir` validation, `unmeasured` word-boundary guard, per-engine smoke scaffolding and updated guide; 238 tests OK. Risk: item 3; independent verifier PASS after two advisories were fixed. Real controller smoke and real images remain pending. Commit: `671d4dc2f`.
- T3 (S4,S5,S6) — DONE for authoring. Save-source TOML for three emulators plus a Proton prefix, fail-closed verifier with 22 assertions, new procedure guide and client-guide update. Real BIOS/memcard/save-state/prefix, Ludusavi/WebDAV integration and real game boot remain pending; no title admitted and no space released from synthetic proof. Commit: `2ba1ebeb5`.
- T4 (S2,S3,S4,S6) — DONE. Synthetic PC launcher manifest, applier with dry-run/`--check`/readback, 5 tests, new guide and schema section in `docs/conventions/runtime-settings-as-code.md`. Real `igdb_id`/`steam_appid`, executable, prefix and controller env remain pending. Commit: `056c27339`.
- T5 (S4,S5,S6) — DONE. Bridge contract as data, worked example, PanSofía four-question gate, one-way identity citation, P0/P1 vs P3/P4 ownership, AI boundary and vault drift recorded without editing the vault. Docs deliverables landed with 0 doc-link findings. Operator still owns the first real admission and P3/P4 prose. Commit: `71c1ca6ae`.

## Log

L1 (user request, verbatim): “exactamente, converti esto en ODD con esas 5 tareas pendientes, y que hagam mucho enfasis en la documentacion!”

L2 (prior user strings carried into this feature, verbatim): “Tengo un joystick de ps 2 y tengo un adaptador USB para el show de PS2. Entonces meto el USB plug into my gabinete, mi PC, puerto USB de mi PC, y enchufo plug ese joystick en ese USB. Así ya lo tengo conectado. Y eso también lo voy a hacer con un joystick de play 4. Y también ese joysti de play 4 tiene Bluetooth.” / “no quiero lidiar con UIs click configurations que son muy liosas. Y al menos tener la opción de hacerlo through API y o config as code idealmente.” / “voy a jugar GameCube y PS1 y PS2. Y PS3. Solo que las PC versions. Es decir, voy a jugar juegos de PlayStation 4 y PlayStation 3 en su PC version.” / “racionalizemos eso y planeemoslo directaemnte relacionandolo con el approach de 'pansofía'. Podemos? que requeriría?”

L3 (evidence): three read-only scouts mapped the concrete gaps. Controller doctrine: XInput→SDL2/hidapi and per-engine remapping (`videogames-controllers.md:19-20`; `arr-stack-games-client.md:53,69-71`); no input config exists in any worktree and the PS2 adapter VID/PID is undocumented (`videogames-controllers.md:79`; `acquisition-sdrl.md:126`). Emulator config-as-code exists only for DuckStation with 9 `managed_keys` and zero input keys (`emu-config-as-code.md:11,42,47,168-183`; `duckstation.toml:29-43`); PCSX2/Dolphin targets are doc-derived and unmeasured (`:178-179,192`). PC path: Clase A uses Proton and does not touch DAT (`.agents/skills/arr-games/SKILL.md:24`; `arr-stack-acquisition-classes.md:21,25`); PC identity is IGDB + Steam appid and there is no falsifiable DAT manifest (`videogames-pc-integration.md:41,47`); no executable Proton/umu/Heroic/Bottles config exists anywhere. Saves live in emulator config dirs or `compatdata/<appid>/pfx/...`, 1–3 GB per prefix (`arr-stack-games-client.md:95,103-104,112-113`). PKM bridge is doctrine only, with the four-question gate, one-way citation and P0–P4 ownership (`puente pansofia biblioteca.md:29,38,42-51,63-69`), and a stale claim at `:95`.

L4 (non-goals): no market-wide engine research; no PS3/PS4 emulation; no UI-click configuration; no writes into the PKM vault; no tracker or source activation; no push or PR. Hardware measurement requires the operator's connected controllers; real title proofs require one operator-chosen title per family.

L5 (user correction, verbatim): “No tengo el adaptador de PS2 y el DS4 conectados. ¿El plan es todo sobre eso? O puedes empezar a ejecutar todo lo demás que no depende del hardware testing aún, ya que no lo tengo en la mano todavía.”
Decision: proceed with all authoring, docs and synthetic verification now. Mark device VID/PID, real controller smoke, real restore and real game boot as pending evidence in each document; never fabricate a measurement.

L6 (closure): all five slices authored, verified and committed. Parent spot check: T1 31/31 cases, T2 238 tests, T3 22/22 assertions, T4 5 tests, T5 doc-links PASS. Scoped doc-link checks PASS on every docs deliverable. Independent verifier covered T2 (`Risk: item 3`) and its two advisories were fixed with RED→GREEN probes. No push or PR. Remaining evidence belongs to the operator: connect both controllers for T1 measurement, choose one retro and one PC title, and supply real save/BIOS/prefix plus a real game boot for T3/T2/T5.
