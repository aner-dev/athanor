# Bully PC: Wine prefix, installer run and Windows-to-Linux doctrine

Scope: host-level Windows compatibility for one Class A PC title. No cluster, no DAT lane, no ROM source, no secret writes.

## Specs

S1. Operator authorization and context, verbatim:
> Ok, entonces respecto a Wine, Proton, Raven y la Gentic Skill y demás, creaste toda la documentación necesaria para crear el ODD y documentar todas esas mejores prácticas. Y si te autorizo a instalar Proton barra wine, aunque Raven en C<unk> parece mejor que Wine, o no aún. Y bueno, decidido eso también crear el prefix, ejecutá todo lo que tenés pendiente, te autorizo. Y por cierto, Dolphin está corriendo con Metroid Prime y lo está haciendo bastante bien. No hay lag ni nada.
> ya lo cerré

S2. Earlier conceptual question, verbatim:
> esto srive de aprendizaje perfecto, como debemos trabajar con situaciones como esta? wine o raven se relacionan? o quiza otros engines? que es proton? tenemos una agentic skill para especificamente ejecutar todo el workflow estructurado para un 'windows -> linux' convertion como este? 2: si raven & wine funcionan para esto, quiza deberiamos usarlos? o es mejor SIEMPRe usar linux archives y NO windows+wine/raven? porque?

S3. Prior finding, verbatim:
> BULLYPC.iso is a Windows installer disc, not PS2

## Tasks

- T1 [S1,S2] Assess package availability and decide Wine-Staging vs Proton vs Raven — parent inline — done.
- T2 [S1] Install Wine-Staging and winetricks with explicit host authorization — parent inline — pending.
- T3 [S1,S3] Create host-private prefix and extract the Windows installer under `~/roms/pc/bully/` — parent inline — pending.
- T4 [S1] Add `wine` enum + `WINEPREFIX` dispatch to game-launch, test-first — delegated writer — pending.
- T5 [S1,S3] Register the Bully title, dry-run, then run the installer through the stack — parent inline — pending.
- T6 [S1,S2] Add a consolidated Windows→Linux decision runbook and close the feature — parent inline — pending.

## Log

L1. User request and authorization, verbatim:
Ok, entonces respecto a Wine, Proton, Raven y la Gentic Skill y demás, creaste toda la documentación necesaria para crear el ODD y documentar todas esas mejores prácticas. Y si te autorizo a instalar Proton barra wine, aunque Raven en C<unk> parece mejor que Wine, o no aún. Y bueno, decidido eso también crear el prefix, ejecutá todo lo que tenés pendiente, te autorizo. Y por cierto, Dolphin está corriendo con Metroid Prime y lo está haciendo bastante bien. No hay lag ni nada.
ya lo cerré

L2. Package evidence: `wine` and `wine-staging` 11.22-1 exist in the `world` repo; `winetricks` 20260125-2 exists; `lib32/steam` exists but no `umu-launcher`, `proton-ge-custom-bin` or standalone Proton package is published in configured repos/AUR search. Kernel 7.1.9-artix1-2 exposes `/dev/ntsync`, which Wine-Staging 11.22 declares as a dependency.

L3. Decision: Wine-Staging is the correct available runtime for this legacy 2008 MSI/DirectX9 installer. Proton remains the default for Steam/GOG/Epic games through umu; it is not installable as a standalone package here. Raven stays pre-alpha C++ with no release, no protonfixes and no GPU evidence: not a replacement.

L4. Scope boundaries: prefix and installed bytes live in `/home/aner/roms/pc/bully/`, outside the DAT-verifiable cluster library. No `manifest.jsonl` VERIFIED entry, no `media/games/pc/` publication, no ROM source, no credentials, no push/PR.

L5. Prior feature evidence: `odd/tasks/game-launch-real-binaries-and-local-ingest.md` closed with real Dolphin launch confirmed by the operator (no lag); sysadmin commits `f7a30f0`, `d29894c`, `1554005`; homelab commits `267b93c5b`, `bd9353957`.

L6. Documentation decision: the WHAT already lives in `docs/research/linux-gaming-wine.md`, `docs/research/windows-compat-raven-rust.md` and `docs/guides/arr-stack-acquisition-classes.md`; the game-launch skills explicitly mark Wine/Proton/Raven integration out of scope. T6 adds `docs/guides/windows-to-linux-game-workflow.md`, a short decision runbook that points to those SSOTs instead of duplicating them.

L7. Prefix work done: `/home/aner/roms/pc/bully/installer` holds 112 extracted files (3.4 GB); `setup.exe` sha256 `cf8ec7322a84da934ebc0ba7f0334ee6076037a003f6344e9f06e0d9e1799c21`, MSI sha256 `5f706f613e499c1b4b61567865da16098df572af68b8c0b174517a16094d7993`. 7z returned 2 because the UDF has a header warning, but all files were extracted and checksums were computed.

L8. Launcher work done: sysadmin gained `wine` enum + `WINEPREFIX` dispatch, registry 18/18 and launcher 37/37 GREEN, `bash -n`/`shellcheck` exit 0. Bully installer title dry-run exits 0 and shows `launch=wine /home/aner/roms/pc/bully/installer/setup.exe`.

L9. Human ran `doas pacman -S --noconfirm wine-staging winetricks`; `wine --version` reports `wine-11.22 (Staging)` and `winetricks --version` reports `20260125`.

L10. Prefix initialization needed one GUI click in the Wine Mono Installer; after accepting it, `wineboot -u` completed and `wine cmd /c echo PREFIX_OK` exited 0. Prefix size: 689 MB.

L11. Silent InstallShield attempt `setup.exe /s /v/qn` exited 253, so the wizard was driven through the GUI: user info accepted, EULA accepted, DirectX 9 installed, game files installed. `Bully.exe` landed at `/home/aner/roms/pc/bully/prefix/drive_c/Program Files (x86)/Rockstar Games/Bully Scholarship Edition/Bully.exe` (8,204,288 bytes). `game-launch` reported `launched=bully-pc-installer`.

L12. Real game launch through `game-launch --title bully-pc --skip-measure` exited 0; `Bully.exe` PID `17949` was observed and a screenshot showed the fully rendered Bullworth campus with HUD and character, not just a process.

L13. Feature closed. No VERIFIED manifest entry, no cluster publication, no push or PR.
