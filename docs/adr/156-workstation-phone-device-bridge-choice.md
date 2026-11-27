# ADR-156: Workstation↔phone device bridge — KDE Connect daemon as the bridge, kcd as the scriptable alternative, messaging kept off the clipboard path

## Status

Proposed

- **Date:** 2026-11-26
- **Deciders:** Aner
- **Technical Domain:** Application / Host desktop
- **Related ADRs:** ADR-150 (desktop client choice), ADR-153 (relay pair), ADR-112 (host writes human-gated), ADR-111 (host credential provisioning)

## Context

There is no decided way to move clipboard content, photos, audio or any file between
the operator's Linux desktop and an Android phone. Today each transfer is improvised:
a messenger, a manual `scp`, or nothing. The SimpleX relay pair exists and is proven,
but using it for this job was measured to be a poor fit — five friction layers, recorded
in [2026-11-26-transport-per-job.md](../til/2026-11-26-transport-per-job.md).

That TIL fixes the rule this ADR obeys: **choose the transport per transfer shape, not
per tool you already own**, and it fixes the reasoning with two arguments worth repeating
because they decide more than the candidate list does:

- **Failure domains.** Routing the clipboard through the relay makes a copy-paste depend
  on the relay node being up, the tailnet, the CLI's protocol version, the phone app
  being in the foreground, and the XFTP quota. A LAN bridge makes it depend on the LAN
  being up. Every added dependency is a way for a paste to fail for a reason nobody will
  guess at 23:00.
- **Storage you pay for.** Files routed through the relay occupy a 5 GiB quota on Longhorn
  and stay there until downloaded or expired. Purpose-built LAN transfer moves the same
  bytes with zero retention.

The operator's question was not "should we adopt KDE Connect" but a resource question
first: *"quiero analizarlo deep quizá KDE Connect es un monstruo en resources y storage
que me va a consumir mucha RAM y CPU"*, and then a runtime question: *"si hay una
alternativa Rust based o en otro lenguaje etcétera que sea mejor"*. Reputation is not
evidence for either, so this ADR measures.

### Vocabulary (fixed by the plan, S6)

| Term | Definition | Members |
|------|------------|---------|
| **Device-integration bridge** | Persistent pairing: clipboard, notifications, media, remote input | KDE Connect, GSConnect, Valent, kcd |
| **LAN file transfer** | One-shot, no pairing | LocalSend, Warpinator, rquickshare, croc (LAN mode) |
| **Folder sync** | Continuous mirror | Syncthing |
| **WAN transfer CLI** | Ticket or code phrase over the internet | croc, magic-wormhole, Sendme/iroh |

### Host facts this ADR measured, because they change the desk research

**A correction to the desk research first.** Log L2 recorded that `kdeconnect` pulls
`plasma-desktoptheme`, `qqc2-desktop-style`, `kio6` and `sshfs` among roughly 47 direct
dependencies. Measured on this host, `plasma-desktoptheme` and `sshfs` are **not** in its
dependency list, and the Plasma *desktop shell* is not pulled at all: `plasma-desktop`,
`plasma-workspace`, `plasma-desktoptheme`, `kded` and `kactivitymanagerd` are all absent
after the install. What KDE Connect brings is **15 KF6 framework libraries** — libraries,
not a desktop environment. That is the difference between "an app with dependencies" and
"an ecosystem attached", and on Artix it is the former.

Measured on the actual host on 2026-11-26 (`odd/tasks/host-device-bridge-choice.md`, L6):

| Fact | Value | Why it decides something |
|------|-------|--------------------------|
| Distribution | Artix Linux, `pacman` + `paru` | `extra/kdeconnect` is not a thing here; the package resolves from `world` at 26.08.3-2 |
| Init | **OpenRC** (`rc-service` present, `systemctl` absent) | `kcd` ships systemd **user** units only, and `/usr/lib/systemd/user/` exists on this host but nothing reads it: kcd has **no supervisor** here |
| Desktop | **i3 on X11** (`i3-wm` only WM; `xclip` present, `wl-clipboard` absent) | Every Wayland clipboard claim in the desk research is inapplicable; both candidates must use the X11 path |
| Flatpak | **not installed** | Valent is Flatpak-only per the desk research, so it is unreachable without first installing the Flatpak stack — a separate host-plane gate |
| Qt6/KF6 | **already present** (16 `qt6-*` packages + KF6 libs) | The marginal cost of KDE Connect is the closure, not the Qt stack: the "~47 dependencies / KDE monster" figure describes a bare host |
| Go toolchain | 1.27.4 present | `kcd`'s AUR build costs no toolchain install |
| Syncthing | `syncthing` + `syncthing-openrc` **already installed** | Folder sync is not greenfield; the gap is the discontinued Android client, not the host |

### These findings are host state, not engine properties — and the host is being replaced

This record was measured on **Artix + OpenRC + i3/X11**. The host is scheduled to move to **Arch +
systemd + Hyprland/Wayland**. The distinction matters, because half of what follows is about the host
and will change, and the other half is about KDE Connect and will not:

| Finding | Kind | After the migration |
|---|---|---|
| Marginal closure (18 packages ≈63 MiB), telephony weight | **engine** | unchanged |
| Own heap 8.8 vs 8.5 MiB; gap is reclaimable Qt6/KF6 mapping | **engine** | unchanged |
| 33 plugins; org maintenance; protocol ownership | **engine** | unchanged |
| Clipboard via `xclip`; input via `xdotool` | **host state** | becomes `wl-clipboard` (`wl-copy`/`wl-paste`) and `ydotool`/`wtype` |
| Tray via XEmbed under `polybar` | **host state** | becomes waybar + SNI (`kstatusnotifieritem` already ships) |
| kcd has **no supervisor** (systemd user units under OpenRC) | **host state** | **disappears**: kcd's shipped units start working |
| No Flatpak host, so Valent is unreachable | **host state** | **disappears**: Flatpak becomes available, Valent becomes a candidate again |
| kcd's clipboard path assumed Wayland (`wl-copy`) and so did not apply | **host state** | **disappears**: on Hyprland the `wl-copy` path is the correct one |

**Therefore the kcd verdict must be re-tested, not inherited.** Three of the four reasons kcd was
deferred are host-state and evaporate on Arch: it gains a supervisor, it gains the correct clipboard
path, and Valent re-enters the field. What remains as an engine-level argument for KDE Connect is
institutional durability and protocol ownership; what remains against it is 3.2× the PSS. Whether that
trade still favours KDE Connect after the migration is an **open question this ADR does not settle**,
and it says so instead of pretending the snapshot is permanent.

One thing that survives the migration for free: the device keypair lives in `~/.config/kdeconnect/`, so
a migration that preserves `/home` preserves the pairing. Deleting that directory forces a re-pair
ceremony on every device — record it as a migration step, not a detail.

### Why kcd is the right thing to put on the bench next to KDE Connect

`kcd` is a headless Go implementation of the KDE Connect protocol (v8) and pairs with the
**same official Android app**. That is what makes this a real A/B rather than a feature
race: the phone side is held constant, so the measured difference is the cost of the
*desktop daemon* — which is exactly the operator's question. A candidate with a different
phone app would confound resource cost with functional difference.

*(Unverified on this host: no phone was paired during the audit. That kcd interoperates
with the official Android client is an upstream claim, not a measurement.)*

## Measurement (T1 / S2)

Installs were executed by the operator under the ADR-112 host-write gate; every number
below was measured by the agent against the real user session bus (`busctl --user list`
reaches the session), not against a synthetic one.

**Marginal installed cost, computed read-only from the package database before any
install** (`pacman -Sp --print-format '%n' kdeconnect` for the closure, `pacman -Si` for
sizes):

| Candidate | New packages | Installed payload | What dominates |
|-----------|--------------|-------------------|----------------|
| KDE Connect 26.08.3-2 | **18** | **≈63 MiB** | Telephony: `qt6-connectivity` drags in ModemManager, `libqmi`, `libmm-glib`, `libmbim`, `ppp` (≈34 MiB) for a plugin this use case does not need |
| kcd 2.0.1-1 | **1** | **12.34 MiB** | One static Go binary; `glibc` was already satisfied |

The desk-research figure of "8,182.0 kB installed / ~47 direct dependencies" describes the
`kdeconnect` package **alone on a bare host**. On this host the Qt6/KF6 base is already
present, so the honest marginal cost is the closure above. The reputation number
overstated the disk cost by roughly an order of magnitude and, more importantly, it was
asking about the wrong thing: **disk was never the problem**.

**Idle footprint, process-group RSS and CPU, measured:**
`/tmp/measure-idle.sh` samples `/proc/<pid>/stat` utime+stime and per-process RSS across
the daemon's process group, every 10 s. Each daemon was run alone, because the two cannot
coexist: both bind the KDE Connect protocol ports (UDP/TCP 1716, TCP 1739-1764), so a
simultaneous run measures a port conflict rather than an idle daemon.

| Metric | KDE Connect 26.08.3-2 | kcd 2.0.1-1 |
|--------|----------------------|-------------|
| Idle RSS over 10 min (mean / max / min) | **52.7** / 53.5 / 40.5 MiB | **13.7** / 19.1 / 8.4 MiB |
| **PSS — memory actually attributable** | **36.3 MiB** | **11.3 MiB** |
| Own heap (`Pss_Anon`) | **8.8 MiB** | **8.5 MiB** |
| File-backed library mappings (`Pss_File`) | 27.5 MiB | 2.8 MiB |
| Mapped objects | 139 | 3 |
| Qt6/KF6 mappings | **yes — 27.5 MiB** | **none** |
| Idle CPU over 10 min | 9 ticks = **0.09 s = 0.015 %** of one core | 6 ticks = **0.06 s = 0.010 %** of one core |
| Threads | 7.0 | 15.7 |
| Supervisor available on this host | D-Bus activation (works without systemd) | none |

**The decisive reading is `Pss_Anon`, and it is not the line anyone expects.** The two daemons'
*own* working memory is essentially identical — **8.8 MiB against 8.5 MiB**. Every megabyte of the
gap between 36.3 and 11.3 is `Pss_File`: Qt6/KF6 libraries mapped into the process, 27.5 MiB of
them, against 2.8 MiB for a static Go binary that maps three objects and no framework at all.

That distinction is the whole answer to *"KDE Connect es un monstruo en resources"*, and it is
the opposite of a figure measured in kilobytes:

- **The app is not the cost. The framework is.** KDE Connect's own code is as frugal as a
  purpose-built Go daemon; what it inherits is a 27.5 MiB mapping of Qt6/KF6.
- **That 27.5 MiB is file-backed and therefore reclaimable.** Under memory pressure the kernel can
  drop those pages and re-read them from disk on next use; the floor is roughly the 8.8 MiB heap.
  kcd's 8.5 MiB of anonymous memory cannot be reclaimed at all. **In a squeeze the two converge**,
  and on an unloaded host KDE Connect appears ~3× larger than it can ever force the host to keep.
- **CPU is not a factor for either.** Nine hundredths of a CPU-second in ten minutes. Nobody choosing
  between these two is choosing on CPU.

This is also why the desk research's "~47 dependencies / 8,182.0 kB installed" framing misled in both
directions at once: it overstated disk (the closure is what matters, and the Qt base was already
here) and it said nothing about the one number that actually differs at runtime.

**What the numbers mean.** `kdeconnectd`'s 52.7 MiB RSS over a 7.27 MiB package is not bloat in the
package, and it is not 52.7 MiB of pressure either: 27.5 MiB of it is file-backed Qt6/KF6 mappings
and the daemon's own heap is 8.8 MiB. `kcd`'s 13.7 MiB over a 12.34 MiB binary is nearly all resident
private memory — a static Go binary maps what it uses and cannot give it back as easily.

## Functional audit (T2 / S4)

Four classes, both candidates, against what this host actually supports. Verdicts use the
closed vocabulary of `.agents/skills/functionality-audit/SKILL.md:29-33`
(`Covered locally` / `Client-side gap` / `Conditional` / `Not a goal` / `Not shipped`) for
capability gaps and ADR-150's `Adopt` / `Reject` / `Defer` for candidate decisions.

| Question | KDE Connect | kcd | Evidence |
|----------|-------------|-----|----------|
| **Clipboard PC→phone** | Yes | Yes | `kcd doctor` measured on this host: `✓ wl-copy / xclip` (X11 path satisfied by the installed `xclip`) |
| **Clipboard phone→PC** | Yes | Yes | Same protocol message. **Conditional on the Android side**: that the app may write the system clipboard in the background is an Android-platform constraint, so this is version- and settings-dependent and must be verified on the operator's actual phone, not assumed |
| **Background behaviour** | Needs `kdeconnectd`, which is **D-Bus activated** by `org.kde.kdeconnect.service` — that works without systemd. Tray indicator needs a systray (`kdeconnect-indicator`); `polybar` is installed | Needs `kcd daemon` running; its systemd user units are **inert under OpenRC**. It exposes a unix socket at `/run/user/1000/kcd/kcd.sock` | Measured: `systemctl` absent, `rc-service` present; package file lists |
| **File ceiling and retention** | No retention; files land in a configured folder. Ceiling is the LAN, not the tool | Same | `kdeconnect-cli`/`kcd share` surfaces |
| **The offline case** (other device asleep) | **No** — both ends must be online | **No** — same protocol | [transport-per-job.md](../til/2026-11-26-transport-per-job.md) matrix |
| **Phone on mobile data** | Needs the tailnet plus a manual peer address | **`kcd connect <ip>` bypasses UDP discovery explicitly** | `kcd --help` (subcommand list, measured) |
| **Scriptable surface** (this repo is agent-driven) | `kdeconnect-cli`, `kdeconnect-app`, `kdeconnect-indicator`, `kdeconnect-sms`, `kdeconnect-handler` | ~25 subcommands: `share`, `clipboard`, `sms`, `contacts`, `call`, `findmyphone`, `lock`/`unlock`, `run`, `mpris`, `volume`, `watch`, `doctor`, `status` | Measured: package file list vs. `kcd --help` |
| **Missing runtime deps on this host** | none observed | `sshfs` absent (`✗ sshfs — install sshfs`): SFTP mount unavailable; config file and cert are generated on first start | `kcd doctor`, measured |

**Capability verdicts for the classes this ADR does not adopt:**

| Class | Verdict | Why |
|-------|---------|-----|
| Store-and-forward delivery (other device offline) | `Not a goal` here | Owned by the relay pair (ADR-153); this ADR does not compete with it |
| Folder sync | `Covered locally` | `syncthing` is already installed and running under OpenRC; the gap is upstream (Android client discontinued), not on this host |
| One-shot LAN file transfer with no pairing | `Conditional` | LocalSend covers it today with no install decision at all; no measured friction justifies a second tool until a transfer fails |

## Runtime column (T3 / S3)

| Candidate | Runtime | Vehicle on this host | Last release | Verdict |
|-----------|---------|----------------------|--------------|---------|
| KDE Connect 26.08.3-2 | C++/Qt6+KF6 | `world` repo + Play/F-Droid | 2026-11 (measured: installed 26.08.3-2) | **Adopt** |
| kcd 2.0.1-1 | Go, static | AUR (`yashi`), release tarball pinned + sha256, `CGO_ENABLED=0` | 2026-11-17 (AUR metadata) | **Defer** as primary, keep as the scriptable fallback |
| Valent | C/GTK4 | **Flatpak only** | 2026-11-22 (desk research) | **Reject** — no Flatpak host, and adopting one to reach a candidate is a bigger install than the candidate |
| GSConnect | JS/GJS, GNOME extension | GNOME Shell only | v74, 2026-10-18 (desk research) | **Reject** — this host runs i3; the dependency is a desktop environment |
| clipboard-sync | Rust (desk research) | unverified vehicle | 2026-10-27, 157 stars | **Reject** — narrower than the bridge class (clipboard only) and its vehicle is unverified here |
| rquickshare | Rust/Tauri | deb/rpm/AppImage/AUR | v0.11.5, **2025-02-23** | **Reject** — ~21 months without a release and a single maintainer; a text-payload LAN tool that does not cover the bridge class |
| LocalSend | Dart/Flutter | Flathub/AUR/deb/AppImage/Play | v1.19.0, 2026-11-24 | **Defer** — right tool for one-shot LAN transfer, no reason to install while no transfer has failed |
| Warpinator | Python3/GTK3 | distro/Flatpak | v2.0.8, 2026-11-25 | **Reject** — LAN file transfer with a group-code default, `Not shipped` for clipboard |
| Syncthing | Go | already installed here | — | **Reject for the bridge class** — no clipboard, and its Android app is discontinued |
| croc / magic-wormhole / Sendme-iroh | Go / Python / Rust | CLI, Termux | 2026-11-21 / 2026-11-26 / 2026-10-21 | **Defer** — WAN CLI class, the one thing a messenger does not cover; separate decision |

Adoption risk is recorded as a **first-class verdict, not a note**: kcd is a single-maintainer
package with **0 AUR votes and 0 popularity**, at a version newer than the desk research
assumed (2.0.1, not the 0.x line). A version that moves fast under one maintainer is not
the same thing as a healthy project; it is a project whose entire continuity is one person.

## Maintenance burden (T6 / S4)

A bridge is a **host-plane daemon that runs between transfers**, which is a different
maintenance class from a cluster workload: it has no GitOps reconciliation, no health
probe, no dashboard, and it fails in the operator's session rather than in a namespace.

**The blast-radius precedent, cited because it already happened here.** A host daemon
that edited one file took out three cluster services: Tailscale overwrote
`/etc/resolv.conf` with MagicDNS `100.100.100.100`, CoreDNS's
`forward . /etc/resolv.conf` began returning SERVFAIL, and cloudflared and headscale
entered crashloop — recovered by restoring `/etc/resolv.pre-tailscale-backup.conf`,
`tailscale set --accept-dns=false`, and restarting coredns → cloudflared → headscale **in
that order** (`.agents/skills/tailscale-enroll/SKILL.md:163`). The lesson generalises to
every candidate in this ADR: a desktop bridge is one careless write away from being a
cluster outage, and nothing in the cluster watches for it.

| Burden | KDE Connect | kcd |
|--------|-------------|-----|
| What runs when idle | `kdeconnectd`, D-Bus activated on demand | `kcd daemon`, started by hand |
| Supervisor | **D-Bus activation** — works without systemd | **none on this host**: packaged units are `/usr/lib/systemd/user/*`, and OpenRC reads none of them. Promoting kcd means writing an OpenRC user service or a wrapper first |
| Upgrade path | distro package, tracks `world` | AUR rebuild per release; single maintainer, 0 votes |
| Re-pairing after a break | device certificates in `~/.config/kdeconnect/`; a lost pairing is a phone-side re-pair | `~/.config/kcd/cert.pem`, generated on first start; same re-pair cost |
| Config as code | configurable, but the useful state is pairing, which is inherently interactive | `~/.config/kcd/kcd.toml` exists but was **absent** on this host (`kcd doctor`: `✗ config file readable — not found … using defaults`), so it runs on defaults until someone writes one |
| Blast radius | session-scoped; no write path outside its own config dirs | same, plus a unix socket at `/run/user/1000/kcd/kcd.sock` |
| Who notices a break | nobody — the symptom is "the paste did not work" | nobody — same symptom |

**The unowned failure mode is the maintenance cost that matters.** Neither candidate has
an alert, a probe, or a dashboard, and this repo has a precedent for exactly that class of
invisible dependency: a cron that wrote state nobody read repaired itself 236 times in
nine days before anything watched it (`AGENTS.md`, host-plane state). A bridge earns the
same treatment or it earns the same fate — but wiring an alert for a desktop daemon is a
separate decision this ADR does not take, and inventing one here would violate the
anti-invention rule.

## Decision

1. **KDE Connect is the device-integration bridge** — the persistent pairing that carries
   clipboard, notifications, media control and remote input between the workstation and
   the phone. It is the `Adopt` because, at the measured cost, the operator's resource
   worry does not survive contact with the numbers (see Consequences for the exact
   trade-off accepted).

2. **kcd is the scriptable fallback, not the default.** It is materially cheaper on PSS (11.3 MiB
   against 36.3) and its CLI is far richer, but on this host it has **no supervisor** (systemd user
   units under OpenRC) and it depends on one maintainer. If KDE Connect's runtime cost ever actually
   bites, kcd is the drop-in that speaks the same protocol to the same phone app — and by then the
   supervision problem is the thing to solve, not an afterthought.

3. **Messaging stays on the relay; the clipboard does not go near it.** ADR-153's relay
   pair remains the store-and-forward leg. No candidate here replaces it and none competes
   with it.

4. **One-shot LAN transfer (LocalSend-class) and WAN CLI transfer (croc-class) are
   deferred, not rejected.** Neither has a measured failure to justify an install today.
   Sending a file to a phone on mobile data is `Conditional`: it works with the tailnet
   plus `kcd connect <ip>`, and it is not solved by installing anything else in this ADR.

5. **Pairing identity never enters Git or OpenBao.** The bridge's certificates are
   device-local (`~/.config/kdeconnect/`, `~/.config/kcd/cert.pem`), generated on first
   start. They are a device's identity, not a provisioned secret, and ADR-111's
   provisioning path is deliberately not extended to them.

## Deployment vehicle

**Verdict: host configuration, decoupled from the cluster. Not a workload.**

The criterion is `docs/conventions/host-plane-vs-cluster.md`; this section is its worked example.
KDE Connect needs four things a pod cannot have — the user's session bus (`org.kde.kdeconnect.service`
is D-Bus activated), a display server socket, per-user audio (`pulseaudio-qt`), and input injection
(`libxtst`, `libfakekey`, `libei`, `libevdev` for the mousepad and remote-keyboard plugins). LAN
discovery is UDP broadcast, which does not cross a pod netns. Giving a pod all of that means mounting
host sockets plus `hostNetwork`, which produces a host process wearing a cluster identity — worse than
a host service, not better.

The ordering argument is decisive and independent of the rest: a pod's lifecycle belongs to the
kubelet, while this daemon's belongs to **whether a human is logged in**. Kubernetes cannot express
"start after an interactive login on a machine the pod does not own".

It would also buy nothing here: single node means no scheduling, scaling or failover benefit, and the
only gain (declarative packaging) is paid for with an activation contract this daemon cannot satisfy —
it serves **no HTTP route**, so there is no route to declare and no CNP peer to describe.

Where it goes instead:

| Artefact | Home |
|---|---|
| Packages, unit, autostart, dotfiles | chezmoi (`~/.local/share/chezmoi/`) |
| Host-plane plan and host ADR | `~/sysadmin/odd/tasks/kdeconnect-host-integration.md`, `~/sysadmin/docs/adr/018-kdeconnect-host-integration.md` |
| Device identity (`certificate.pem`, `privateKey.pem`) | `~/.config/kdeconnect/`, mode 600 — never Git, never OpenBao (ADR-111) |
| This decision and the criterion | this repo |

Referenced by path, never copied: the host configuration will move before this record does.

## Consequences

### Positive

- **The resource question is answered with numbers, not reputation.** The feared "KDE
  monster" is ~63 MiB of disk (mostly a telephony stack), a **36.3 MiB PSS of which 27.5 MiB is
  reclaimable framework mapping**, and an own heap of 8.8 MiB indistinguishable from the 8.5 MiB of
  a purpose-built Go daemon. CPU is 0.015 % of one core. The genuine finding is that the cost is the
  framework, and the framework is the part the kernel can take back.
- **The decision is reversible and cheap to reverse.** Both candidates are a `pacman -Rns`
  away, speak the same protocol, and pair with the same phone app. Switching is not an
  architectural commitment — the ADR-150 pattern, applied to a bridge instead of a player.
- **Two classes stay uninstalled on purpose.** Folder sync is already covered locally;
  one-shot LAN transfer stays deferred until it fails. The plan's anti-invention rule
  (`.agents/skills/functionality-audit/SKILL.md:20`) is honoured by installing nothing that
  has not failed.

### Negative / Trade-offs

- **The default choice is the larger one at idle** — 36.3 MiB PSS against 11.3 MiB, 52.7 MiB RSS
  against 13.7 MiB — accepted in exchange for org maintenance, D-Bus activation without systemd, and
  a release cadence backed by a foundation rather than one person. This is a deliberate trade of
  reclaimable page cache for continuity risk, and it is the one place where the measurement and the
  verdict point in different directions. The gap is smaller than RSS suggests and larger than zero.
- **The telephony dependency is dead weight.** Roughly 34 MiB of ModemManager/libqmi/libmbim/ppp
  arrives as a hard dependency of `qt6-connectivity` for an SMS plugin this use case does not
  use. It cannot be excluded without excluding the package.
- **The Android side is unmeasured.** No phone was paired. Clipboard phone→PC is
  platform-constrained (background clipboard writes), and "bidirectional" is therefore a
  claim to verify on the actual device before promising it.
- **`kcd`'s supervision gap is real, not cosmetic.** If the fallback is ever promoted, the
  first task is an OpenRC user service or a wrapper; the packaged systemd units are dead
  files here.

## Considered Options

| Option | Verdict | Why |
|--------|---------|-----|
| KDE Connect as the bridge | **Adopt** | Measured cost is the framework, not the app; D-Bus activation works under OpenRC; org-maintained; the same phone app kcd needs |
| kcd as the bridge | **Defer** | 3.2× cheaper on PSS (11.3 vs 36.3 MiB) and a better CLI, but single maintainer, 0 AUR votes, and no supervisor on this host |
| Valent as the bridge | **Reject** | Flatpak-only, and this host has no Flatpak; the vehicle costs more than the candidate |
| GSConnect as the bridge | **Reject** | GNOME Shell extension; this host runs i3 |
| Clipboard over the SimpleX relay | **Reject** | Measured five friction layers; wrong failure domain and self-inflicted storage ([transport-per-job.md](../til/2026-11-26-transport-per-job.md)) |
| LocalSend as the bridge | **Reject** for this class / **Defer** for its own | `Not shipped` clipboard; right tool for one-shot LAN transfer, which has not failed yet |
| Warpinator | **Reject** | LAN transfer only, insecure-mode default group code, no clipboard |
| rquickshare | **Reject** | Stale since 2025-02-23, single maintainer, text payload only |
| clipboard-sync | **Reject** | Narrower than the class and its vehicle is unverified on this host |
| Syncthing as the bridge | **Reject** | No clipboard; folder sync is already covered locally and the Android client is discontinued |
| Do nothing / keep improvising | **Reject** | The current practice is a messenger or a manual `scp`, which is exactly the condition that produced the TIL |

## Related ADRs (T5 / S7)

| ADR | Interaction | How this ADR stays consistent |
|-----|-------------|-------------------------------|
| **ADR-150** (desktop client choice) | Same *shape* of decision: a desktop client on the operator's machine, not a cluster workload | Follows its mold (Considered Options with Adopt/Reject/Defer, explicit rejection reasons) and its principle that a client is UX, not architecture. No chart-vehicle question arises: nothing here is a cluster workload |
| **ADR-153** (relay pair) | The relay stays; this ADR must not cannibalise it | Decision §3 keeps messaging on the relay and rejects the clipboard-over-relay path the TIL measured. No change to ADR-153's PKI or VIP |
| **ADR-112** (scoped debug capability / host writes human-gated) | Package installs on the host are not an agent act | The audit respected it exactly: the operator ran `pacman -S` and `paru -S`; the agent measured against the live session. No doas path was opened for this work, and this ADR requests none |
| **ADR-111** (host credential provisioning under one unlock) | A pairing certificate looks like a credential but is not a provisioned secret | Decision §5 keeps device-local keys out of Git and out of OpenBao; no new contract entry, no `host:seed` step |
| **ADR-131** (Longhorn lifecycle) / storage doctrine | The rejected relay path would have consumed a 5 GiB XFTP quota | Cited through the TIL's storage argument; this ADR adds no cluster storage at all |

## References

- `odd/tasks/host-device-bridge-choice.md` — the plan, S1-S7, and Log L1-L6 (including the
  lane move and the first host-plane measurements)
- [docs/til/2026-11-26-transport-per-job.md](../til/2026-11-26-transport-per-job.md) — the
  per-job matrix and the two arguments (failure domains, storage) this ADR obeys
- `.agents/skills/functionality-audit/SKILL.md:20,22,29-33` — anti-invention rule and the
  closed verdict vocabulary
- `.agents/skills/tailscale-enroll/SKILL.md:163` — host-plane blast-radius precedent used in
  the maintenance section
- ADR-150, ADR-153, ADR-111, ADR-112 — interaction table above
- Upstream: KDE Connect (protocol v8, ports 1716/1739-1764, `org.kde.kdeconnect.service`);
  `bethropolis/kcd` 2.0.1 (release tarball pin, `kcd doctor`); LocalSend, Warpinator,
  Syncthing, Valent, rquickshare — versions and dates as recorded in the plan's Log L2
