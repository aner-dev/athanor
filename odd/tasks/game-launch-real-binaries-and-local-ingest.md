# Game launch: real binaries, Proton route and local Metroid ingest

Scope: host-side game-launch stack and host-local ROM root. No cluster, no ROM sources, no VERIFIED publication.

## Specs

S1. Original request, verbatim:
> Con el agente skill stack que creamos para toda la manipulación de esos ISO files y 7 zip hace todo el workflow necesario para poder abrir y ejecutar esos dos archivos en los emuladores correspondientes. Tengo Dax Station, pero ese solo sirve para PS1. ¿Necesitamos otro emulador para juegos de PS2 como ese Bully o no? Y ya tengo Dolphin, así que Metroid Prime debería correr ahí.

S2. Operator's conceptual follow-up, verbatim:
> esto srive de aprendizaje perfecto, como debemos trabajar con situaciones como esta? wine o raven se relacionan? o quiza otros engines? que es proton? tenemos una agentic skill para especificamente ejecutar todo el workflow estructurado para un 'windows -> linux' convertion como este? 2: si raven & wine funcionan para esto, quiza deberiamos usarlos? o es mejor SIEMPRe usar linux archives y NO windows+wine/raven? porque?

S3. Operator choice for Metroid, verbatim:
> Local sin publicar

S4. Operator choice for the stack, verbatim:
> Sí, arreglar stack

## Tasks

- T1 [S1,S2] Answer the platform/engine decision: BULLYPC.iso is PC installer, not PS2; Dolphin is correct for GameCube; Proton/Wine/Raven concepts and scope — parent inline — done.
- T2 [S4] Add real-binary mapping and Proton support to game-launch, test-first, in a sysadmin worktree — parent inline — done, sysadmin commit `d29894c`.
- T3 [S3] Extract Metroid Prime CISO to `~/roms/verified/gc/`, record provenance, validate with `dolphin-tool`, no `manifest.jsonl` VERIFIED entry — parent inline — done.
- T4 [S1,S4] Create a real `titles.toml` Dolphin entry and verify `game-launch.sh --dry-run` — parent inline — done, sysadmin commit `d29894c`.
- T5 [S2-S4] Run focused tests, shellcheck, real dry-run, close the feature and report the Bully decision still pending operator installation consent — parent inline — done.

## Log

L1. User request, verbatim:
Con el agente skill stack que creamos para toda la manipulación de esos ISO files y 7 zip hace todo el workflow necesario para poder abrir y ejecutar esos dos archivos en los emuladores correspondientes. Tengo Dax Station, pero ese solo sirve para PS1. ¿Necesitamos otro emulador para juegos de PS2 como ese Bully o no? Y ya tengo Dolphin, así que Metroid Prime debería correr ahí.

L2. Operator follow-up, verbatim:
esto srive de aprendizaje perfecto, como debemos trabajar con situaciones como esta? wine o raven se relacionan? o quiza otros engines? que es proton? tenemos una agentic skill para especificamente ejecutar todo el workflow estructurado para un 'windows -> linux' convertion como este? 2: si raven & wine funcionan para esto, quiza deberiamos usarlos? o es mejor SIEMPRe usar linux archives y NO windows+wine/raven? porque?

L3. Operator selections: Metroid = "Local sin publicar"; stack = "Sí, arreglar stack". Bully route left open pending the conceptual answer.

L4. Evidence gathered read-only: `BULLYPC.iso` is a UDF Windows installer DVD (`Autorun.inf`, `Bully Scholarship Edition.msi`, `Data1.cab`, `dx9/`), sha256 `8cb5be7135d50ba1bb1e5db4f97eb6310498ecd25bc98f38b45f154cf0722688`; Metroid 7z contains `Metroid Prime (USA) (Rev 2).ciso`, sha256 `f168d1da2ab7055c1b7fa4976c69d93c17a59057dfca936871a6539958825ffd`, header `GM8E01` Rev 2, vendor note ties it to Redump ISO CRC `61592372` / SHA-1 `1A737910B55B59C6AD91BE9E3E3C43517FD52EFB`.

L5. Host facts: `dolphin-emu` (Dolphin 2609), `duckstation-qt`, `pcsx2` exist; no `proton`, `wine`, `heroic`, `bottles` in PATH. `game-launch.sh` uses the registry enum value directly as the binary, so `dolphin`/`duckstation` would fail closed.

L6. Decision for T1: classify by bytes first, then use the cheapest door per title. This Bully image is Class A PC and needs Proton/Wine installer handling, not PCSX2. Raven is pre-alpha C++ (not Rust), has no release, no protonfixes and no Vega 7 numbers; it is a curiosity, not a runtime choice here. No dedicated Windows→Linux agentic skill exists; `emulator-observability` and `game-launch` explicitly mark Wine/Proton/Raven out of scope, while `docs/research/linux-gaming-wine.md` and `docs/research/windows-compat-raven-rust.md` own the WHAT.

L7. Metroid route: local play only. Extract to `~/roms/verified/gc/`, validate with `dolphin-tool header`/`verify`, write provenance under `~/roms/enrichment/`, do not create a `manifest.jsonl` VERIFIED line, do not publish to cluster.

L8. Stack route: work in a worktrunk based on the committed game-launch HEAD, because those files are not yet on `main`. Add an explicit enum→binary map and a `proton` enum with a Proton prefix runner; keep synthetic tests green and add RED tests for the new behavior.

L9. Verification: RED registry 15 pass/1 fail and launch 12 pass/20 fail; GREEN registry 16/16 and launch 32/32, both exit 0. `bash -n` and `shellcheck scripts/game-launch.sh` exit 0. Differential check with an unchanged `pcsx2` entry showed only the intended new `binary=pcsx2` line and helper paths from the worktree; the launch argv was identical. Real `dolphin-emu` dry-run resolved the CISO path and exited 0.

L10. Commits: sysadmin ODD `f7a30f0`, sysadmin implementation and registry `d29894c`. No push or PR.

L11. Real launch exposed a second defect: `dolphin-emu: error: no such option: --profile` (exit 134). The earlier synthetic stubs accepted arbitrary flags. Fixed test-first in sysadmin commit `1554005`: no `--profile` for any real emulator, Dolphin alone accepts optional `user_dir` as `-u <path>`, `config_profile` is metadata only. GREEN: registry 17/17, launch 35/35, `bash -n` and `shellcheck` exit 0.

L12. Real launch after the fix: `launch=/usr/bin/dolphin-emu /home/aner/roms/verified/gc/Metroid Prime (USA) (Rev 2).ciso`; Dolphin PID `29016` observed running. No Bully install, no manifest VERIFIED entry, no cluster write.
