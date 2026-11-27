# host-device-bridge-choice — pick the transport for clipboard and file movement between the workstation and the phone

There is no decided, audited way to move clipboard content, photos, audio or any file between the
operator's Linux desktop and an Android phone. Today each transfer is improvised: a messenger, a
manual scp, or nothing. The SimpleX relay pair exists and is proven, but using it for this job was
measured to be a poor fit (five friction layers, `docs/til/2026-11-26-transport-per-job.md`), so the
choice needs a real audit of the device-integration and LAN-transfer class rather than the tool that
happens to be at hand.

Status: Draft. Date: 2026-11-26 (last Status change).

Branch `feat/host-device-bridge` from `forgejo/main` (opened as the hook lane
`odd/host-device-bridge-choice`, moved here by operator decision, L6). Delivery: `ask-on-risk`. Test runner:
`none (this lane installs nothing without the operator; every verification is a human-executed install
followed by measurement on the host)`.
Lane: none — read-only audit. The repo has no host-plane lane; package installs and host writes are
human-gated per ADR-112 and `docs/guides/rss-security-host-inventory.md:40`, so this plan produces
verdicts and evidence, never installs.

## Where this stopped, and what to read first

**Stopped at: audit complete, decision recorded in
[ADR-155](../../docs/adr/155-workstation-phone-device-bridge-choice.md) (Proposed), no phone paired.**
Both candidates were installed under the operator's ADR-112 gate and measured over ten-minute
windows (L7). What remains unproven is not an install: it is that the bridge actually moves
a clipboard or a file, which needs a real phone on the other end.

Reading order for a fresh session: the Specs section (what the audit must answer), then **L2 below**
(the evidence already collected, so nobody repeats it), then task T1.

## Specs

- **S1.** "crear alguna markdown file que sirva como hook para un nuevo dd donde le diga al agente:
  'che, en donde quedo lo de KDE Connect analysis y todas las apps relacionadas a eso?' y que tenga
  todo el contexto para seguir ese ODD analisis." — this document is that hook: a fresh session must
  resume from it without re-deriving anything in the Log.
- **S2.** "quiero analizarlo deep quizá KDE Connect es un monstruo en resources y storage que me va a
  consumir mucha RAM y CPU" — the audit must answer resource cost on this host, by measurement, not
  by reputation: idle RAM, idle CPU, transitive installed size, and what runs between transfers.
- **S3.** "si hay una alternativa Rust based o en otro lenguaje etcétera que sea mejor" — the candidate
  set is not closed at KDE Connect; runtime is a first-class column because a Rust or Go single binary
  has a materially different dependency and maintenance profile from a Qt/KF6 stack.
- **S4.** "también el valor funcional que provee, la maintenance workload, etc. Basicamente todo lo que
  conlleva el análisis y audit de un workload" — the audit covers functional value, maintenance
  burden, security surface and failure modes, using the closed verdict vocabulary of
  `.agents/skills/functionality-audit/SKILL.md:29-33` and honouring its anti-invention rule at `:20`.
- **S5.** "no simplemente un 'si, despeguemos KDE Connect'" — the output is a decision record in
  `docs/adr/` following the mold of **ADR-150** (desktop client choice, Considered Options table with
  Adopt/Reject/Defer verdicts), status Proposed, `scripts/check-adr.sh` green.
- **S6.** "2: como se las llamaría terminologicamente a las apps como KDEConnect? localsend e.g." —
  the class names are fixed here and used consistently afterwards: **device-integration bridge**
  (persistent pairing: clipboard, notifications, media, remote input), **LAN file transfer** (one-shot,
  no pairing), **folder sync** (continuous mirror), **WAN transfer CLI** (ticket or code phrase over
  the internet). New vocabulary goes through `.agents/skills/homelab-vocabulary/SKILL.md`.
- **S7.** The decision must not contradict existing records: ADR-150 (desktop client choice), ADR-153
  (the relay pair, client-agnostic), ADR-112 (host writes human-gated), ADR-111 (host credential
  provisioning). Cite them, do not silently diverge.

## Tasks

- T1 [x] S2 — Measure what desk research could not: with the operator, install the top two candidates, then record idle RSS, idle CPU over 10 minutes, transitive installed size, and how many extra libraries a non-KDE desktop inherits. Route: inline. Done — L7.
- T2 [x] S4 — Functional audit per candidate against the four classes of S6: clipboard direction and background behaviour, file size ceiling and retention, the offline case, and the phone-on-mobile-data case. Closed verdict set only. Route: inline. Done — ADR-155 §Functional audit.
- T3 [x] S3 — Close the runtime column with Valent, kcd, clipboard-sync and rquickshare plus anything new; record adoption risk (single maintainer, months since release) as a first-class verdict. Route: inline. Done — ADR-155 §Runtime column.
- T4 [x] S5 — Write the ADR (Proposed) with the Considered Options table, the T1 measurement table and explicit rejection reasons; run `scripts/check-adr.sh`. Route: inline. Done — ADR-155, checker green.
- T5 [x] S7 — Cross-check the ADR against ADR-150, ADR-153, ADR-112 and ADR-111 and record each interaction. Route: inline. Done — ADR-155 §Related ADRs.
- T6 [x] S4 — Write the maintenance-burden section, including the host-plane blast-radius precedent: a host daemon overwrote `/etc/resolv.conf` and took CoreDNS, cloudflared and headscale down (`.agents/skills/tailscale-enroll/SKILL.md:163`). Route: inline. Done — ADR-155 §Maintenance burden.

## Log

- L1 (user, verbatim, 2026-11-26): "1: crear alguna markdown file que sirva como hook para un
  nuevo dd donde le diga al agente: 'che, en donde quedo lo de KDE Connect analysis y todas las apps
  relacionadas a eso?' y que tenga todo el contexto para seguir ese ODD analisis."
  Prior turn, verbatim: "2: como se las llamaría terminologicamente a las apps como KDEConnect?
  localsend e.g. seríá Tópico de research independiente en sí crees que podés cubrirlo con un multi
  scouting research en paralelo ahora mismo? o sería un tópico más grande de decisión para otra sesión
  work tree y odd aparte?? porque quiero analizarlo deply quizá KDE Connect es un monstruo en
  resources y storage que me va a consumir mucha RAM y CPU y/o si hay una alternativa Rust based o en
  otro lenguaje etcétera que sea mejor. también el valor funcional que provee, la maintenance
  workload, etc. Basicamente todo lo que conlleva el análisis y audit de un workload! eso es lo que
  necesita! no simplemente un 'si, despeguemos KDE Connect'."
- **L2** (desk research done in the parent session, 2026-11-26; two read-only scouts, web + repo).
  Facts already established — do not re-derive:

  | Candidate | Runtime | Vehicle | Daemon | Clipboard | Transport | Maintenance signal |
  |---|---|---|---|---|---|---|
  | KDE Connect | C++/Qt6+KF6 | distro pkgs, Play, F-Droid | `kdeconnectd`, D-Bus activated | two-way, plugin | LAN only: UDP/TCP 1716, TCP 1739-1764 | active, org-maintained, issues on Bugzilla |
  | GSConnect | JS/GJS | GNOME extension | session service | two-way | same KDE Connect protocol | v74 2026-10-18, community-only, "no dedicated developers" |
  | Valent | C/GTK4 | Flatpak (UNVERIFIED) | — | via KDE Connect protocol | LAN | 929 stars, active 2026-11-22 |
  | LocalSend | Dart/Flutter (+Rust build) | Flathub, Snap, AUR, deb, AppImage, Play | tray, `--hidden` | none (one-shot text only) | LAN TCP+UDP 53317, self-signed TLS | v1.19.0 2026-11-24, 1,046 open issues |
  | Warpinator | Python3/GTK3 | Mint/Ubuntu, Arch, Flatpak | no unit; exits after 60 min in insecure mode | none | LAN 42000/42001 TCP, group code default "Warpinator" | v2.0.8 2026-11-25 |
  | Syncthing | Go | single binary | persistent user service | none | LAN + global discovery/relay | official Android app discontinued (1.28.1, 2024-12-03), forks disputed |
  | rquickshare | Rust/Tauri | deb/rpm/AppImage/AUR/Nix | tray | text payload | LAN only, mDNS + BT wake | v0.11.5 2025-02-23, single maintainer |
  | kcd | Go | AUR/deb/rpm/tar, systemd user socket | headless daemon | two-way via `wl-copy` | KDE Connect protocol ports | 25 stars, single maintainer, claims "0.0% idle CPU" |
  | clipboard-sync | Rust | UNVERIFIED | — | Linux to Android clipboard | LAN per README | 157 stars, active 2026-10-27 |
  | Sendme/iroh | Rust | cargo, CLI only, no Android client | foreground | none | internet, hole punching + relay | v0.37.1 2026-10-21 |
  | croc | Go | static binary, Termux | none | none | internet p2p + relay, PAKE code | v11.6.6 2026-11-21, single maintainer |
  | magic-wormhole | Python | PyPI, distro, snap | none | none | internet mailbox + transit relay | 0.25.0 2026-11-26 |

  Measured footprint, the operator's main worry: Debian trixie `kdeconnect` is a 1,183.3 kB package,
  **8,182.0 kB installed**, with roughly **47 direct dependencies** including about 20 KF6 libraries,
  `plasma-desktoptheme`, `qqc2-desktop-style`, `kio6` and `sshfs`. Arch `extra/kdeconnect`
  26.08.3-2: package 1.5 MB, installed 7.2 MB. **The transitive closure (Qt6 + KF6) is UNVERIFIED and
  unpublished upstream — that is task T1.**

  Repo doctrine that shapes the lane, already extracted (cite, do not re-read): the lane taxonomy has
  five cluster-scoped values and no host lane (`docs/conventions/implementation-lanes.md:27-33`),
  which is why this plan declares `Lane: none`; host writes are human-gated (ADR-112 and
  `docs/guides/rss-security-host-inventory.md:40`, which forbids package installs in agent flows);
  `docs/conventions/hardware-limits.md:24,79,82` budgets cluster requests only and admits host-plane
  consumption is real but unaccounted; `functionality-audit/SKILL.md:20,22,29-33` forbid inventing
  needs and fix the verdict vocabulary.
- **L3** (state at handoff, 2026-11-26): the parent session pivoted to closing T13 of
  `odd/tasks/smp-relay-pilot.md` with the **desktop SimpleX client** — a messaging job, the relay's
  actual purpose — and stopped there. Nothing in this plan has been installed, measured or decided.
  The conclusion that motivated this plan is recorded in `docs/til/2026-11-26-transport-per-job.md`:
  a messenger is the right transport for asynchronous cross-network delivery and the wrong one for
  same-network clipboard or file movement.
- **L4** (decisions taken before this plan, binding on it): the SimpleX relay pair stays and is used
  for messaging and offline handoff; it is **not** the clipboard transport. Any candidate chosen here
  must coexist with that, not replace it.
- **L5** (this document's own defect, recorded because it will bite again): two in-place rewrites of
  this file corrupted it, because the prose mentions section names and a naive string split matched
  those mentions instead of the headings. Rewriting the file whole was the fix; a scripted surgical
  edit on Markdown that talks about its own structure is not worth the risk.
- **L6** (lane move and the first host-plane measurement, 2026-11-26). Operator decisions, verbatim:
  "Traer el doc como commit #1 acá" and "Instalá KDE Connect + kcd, medí, desinstalá". The plan now
  lives on `feat/host-device-bridge` as that branch's first commit. Host facts measured read-only
  **before** any install; where they contradict L2, they win:
  - **The desktop is i3 on X11, not Wayland.** `i3-wm` is the only WM installed, `wl-clipboard` and
    `wl-copy` are absent, `xclip` is present. L2's `kcd` clipboard row ("two-way via `wl-copy`") does
    not describe this host, and no candidate's Wayland clipboard path applies here.
  - **Init is OpenRC, not systemd.** `rc-service` is present, `systemctl` is absent, elogind provides
    `loginctl`. `kcd` ships a systemd *user* unit, so on this host it has no supervisor at all and can
    only run as a plain foreground process — a maintenance finding, not a detail.
  - **No Flatpak host is installed**, so Valent (Flatpak-only per L2) is unreachable without first
    installing the whole Flatpak stack, which is a separate host-plane gate.
  - **`syncthing` and `syncthing-openrc` are already installed here**, so folder sync is not a
    greenfield candidate; the gap is its discontinued Android client (L2), not the host side.
  - **KDE Connect's marginal cost, measured rather than quoted.** `pacman -Sp --print-format '%n'
    kdeconnect` resolves to **18 new packages**, whose `Installed Size` sums to **≈63 MiB**, because
    the Qt6/KF6 base is already present (16 `qt6-*` packages plus the KF6 libraries). The 8,182.0 kB
    figure in L2 is the package alone and overstates this host's cost by roughly an order of
    magnitude. Most of what remains is telephony: `qt6-connectivity` drags in ModemManager, `libqmi`,
    `libmm-glib`, `libmbim` and `ppp` (≈34 MiB) only for the SMS/telephony plugin this use case does
    not need.
  - **The user session bus is reachable from agent shells** (`busctl --user list` lists `keepassxc`
    and `xdg-desktop-portal`), so once the operator installs, the RSS/CPU half of T1 is
    agent-executable against the real session rather than a synthetic one.
  - Artix has no `extra/kdeconnect`; the package resolves from the `world` repository at 26.08.3-2.
    `paru` 2.2.1 is present, which is how the AUR candidates (`kcd`, `rquickshare`) are reachable.
- **L7** (T1 closed on the real host, 2026-11-27). The ten-minute windows were lost once to a host
  reboot at 08:49, which purged `/tmp` along with the harness; the run was repeated from
  `~/.cache/device-bridge-audit/`. Both daemons were measured **alone**, because they bind the same
  protocol ports (UDP/TCP 1716, TCP 1739-1764) and a simultaneous run measures a port conflict rather
  than an idle daemon.

  | | `kdeconnectd` | `kcd daemon` |
  |---|---|---|
  | Window / samples | 592 s / 60 | 593 s / 60 |
  | RSS mean (max / min) | 52.7 (53.5 / 40.5) MiB | 13.7 (19.1 / 8.4) MiB |
  | **PSS** | **36.3 MiB** | **11.3 MiB** |
  | Own heap (`Pss_Anon`) | **8.8 MiB** | **8.5 MiB** |
  | File-backed mappings | 27.5 MiB (Qt6/KF6) | 2.8 MiB (no Qt at all) |
  | Mapped objects | 139 | 3 |
  | Threads | 7.0 | 15.7 |
  | Idle CPU | 9 ticks = 0.015 % of one core | 6 ticks = 0.010 % |

  Marginal disk: KDE Connect **18 packages ≈63 MiB** (≈34 MiB of it telephony: ModemManager,
  `libqmi`, `libmm-glib`, `libmbim`, `ppp` via `qt6-connectivity`); kcd **1 package, 12.34 MiB**.

  Corrections established by measurement rather than by argument:
  - The two daemons' **own heaps are equivalent** (8.8 vs 8.5 MiB); the entire PSS gap is
    file-backed Qt6/KF6 mapping, which is reclaimable under pressure. The "monster" is page cache,
    not working set.
  - **The Plasma desktop shell is not pulled.** `plasma-desktop`, `plasma-workspace`,
    `plasma-desktoptheme`, `kded` and `kactivitymanagerd` are absent after the install, and
    `plasma-desktoptheme`/`sshfs` are not in the package's dependency list on Artix — correcting L2.
    What enters is 15 KF6 **framework** libraries, which are libraries, not an ecosystem.
  - Functional surface, measured: **33 plugins** in the `kdeconnect` package; `kcd doctor` on this
    host reports `✓ notify-send`, `✓ xclip` (X11 path satisfied), `✓ xdotool`, `✗ sshfs` (absent),
    with config and certificate generated on first start.
  - Decision recorded in `docs/adr/155-workstation-phone-device-bridge-choice.md` (Proposed).
  - **Still unproven, and the plan does not pretend otherwise:** no phone was ever paired, so no
    clipboard and no file actually crossed. Every functional claim above is protocol, CLI-surface or
    `doctor` evidence — not a transfer.
