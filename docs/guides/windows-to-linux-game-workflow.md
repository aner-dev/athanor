# Windows games on Linux — decision runbook

Use the cheapest door per title: **native Linux build → Proton → Wine-Staging → emulation**. Raven is pre-alpha C++ with no release and no GPU evidence; it is not a runtime choice here. This runbook is a router: the decision lives in the linked research docs, and the launcher contract lives in the `game-launch` skill.

## Quick path

1. Identify the bytes with `file`, `7z l` and the internal manifest. An MSI, `setup.exe` or `Autorun.inf` means a Windows installer; a console header means an emulator case.
2. Ask for a native Linux build first. If none, use Proton where a Proton build is available; for a legacy Win32 installer use Wine-Staging with a per-title prefix.
3. Create the prefix under a host-private path, register the title, then run the installer through `game-launch`.
4. Verify by effect: the installed executable starts, input works and nothing was written to the DAT lane or cluster library.

## Details

| Topic | Decision |
|-------|----------|
| Wine | Reimplements Windows DLLs in-process; translates API calls, not CPU instructions. Good for legacy Win32 installers with a dedicated prefix. |
| Proton | Wine plus Steam Runtime, DXVK/VKD3D and protonfixes. Default for Steam/GOG/Epic titles where available; still not an emulator. |
| Raven | Separate pre-alpha C++ compatibility runtime; no release, no protonfixes, no Vega 7 numbers. Reconsider only after a release and real-GPU evidence. |
| Frontends | Bottles, Heroic, Lutris and umu are runners or wrappers around Wine/Proton, not new engines. DOSBox/86Box are for DOS/Win9x. |
| Host reality | Wine-Staging 11.22 and `winetricks` are in the `world` repo; no standalone Proton/umu package was found in configured repos/AUR. Kernel 7.1.9 exposes `/dev/ntsync`, which Wine-Staging uses. |
| Bully case | `BULLYPC.iso` is a 2008 Windows installer DVD (MSI + DirectX 9 CABs), not PS2. Bytes stay in `/home/aner/roms/pc/bully/`; prefix in `/home/aner/roms/pc/bully/prefix`. No `manifest.jsonl` VERIFIED entry and no `media/games/pc/` publication. |
| game-launch | `wine` uses `prefix_path` → `WINEPREFIX` and argv `wine <content> [passthrough]`. `proton` uses `prefix_path` → `STEAM_COMPAT_DATA_PATH` and argv `proton run <content>`. Real emulators get no `--profile`; Dolphin uses `-u <user_dir>` when declared. |
| Agentic routing | No dedicated Windows→Linux skill exists. `game-launch` and `emulator-observability` explicitly mark Wine/Proton/Raven out of scope; use the research docs below as the WHAT and the launcher as the HOW. |

## Checklist

- [ ] Title classified by bytes, not filename.
- [ ] Native / Proton / Wine decision recorded in the ODD log.
- [ ] Prefix lives under host-private storage, never in `media/games`.
- [ ] Registry validates and `--dry-run` shows the expected binary, env and argv.
- [ ] No VERIFIED manifest entry and no cluster publication for PC installers.
- [ ] Launch verified by effect, not only by process existence.

## Next step

For the per-title acquisition rule, read [arr-stack-acquisition-classes.md](arr-stack-acquisition-classes.md). For the runtime comparison, read [linux-gaming-wine.md](../research/linux-gaming-wine.md) and [windows-compat-raven-rust.md](../research/windows-compat-raven-rust.md). For the executable contract, read `skills/game-launch/` in the sysadmin repo.
