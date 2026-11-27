# Curated upstream research — Tailscale Android + Headscale custom control plane

Compiled 2026-11-23 from official sources during the `vpn.athanor.fyi` /
phone re-enroll debugging lane. Purpose: one local reference for the mobile
login flow, so no agent has to re-derive it from chat memory or blogs.

## Sources (official / canonical)

| Source | URL | What it settles |
| --- | --- | --- |
| Headscale — Connecting an Android client | `https://github.com/juanfont/headscale/blob/main/docs/usage/connect/android.md` | The exact two-step flow: `Use an alternate server` FIRST, then `Use an auth key`. The `Log in` button is NOT for pre-auth keys. |
| Headscale — Registration methods | `https://github.com/juanfont/headscale/blob/main/docs/ref/registration.md` | pre-authenticated key semantics (single-use, expiry, tags from key). |
| Headscale — Getting started | `https://github.com/juanfont/headscale/blob/main/docs/usage/getting-started.md` | `/health` as reachability gate before enrolling. |
| Tailscale — custom coordination server | `https://tailscale.com/docs/how-to/set-up-custom-coordination-server` | Clients can point at a self-managed control server (Headscale). |
| Tailscale — system policies (`LoginURL`) | `https://tailscale.com/docs/features/tailscale-system-policies` | `LoginURL` policy supported on Android/iOS/Linux/macOS/tvOS/Windows — a device-management alternative to manual taps. |
| Tailscale — Install on Android | `https://tailscale.com/docs/install/android` | Android 8+; official app. |
| Tailscale issue #16001 | `https://github.com/tailscale/tailscale/issues/16001` | "No way to log in with Android client using custom server URL AND preauth key" — the exact UX trap hit here. |
| Headscale issue #2616 | `https://github.com/juanfont/headscale/issues/2616` | Follow-up documentation request for Android auth-key flow (closed, docs now exist). |
| Tailscale Android PR #45 | `https://github.com/tailscale/tailscale-android/pull/45` | Origin of the 3-dots → custom server menu. |
| Tailscale blog — reimagined Android app | `https://tailscale.com/blog/android` | Fast user switching, custom server, auth-key sign-in without browser (2024-05-15). |

## The canonical Android login flow (verbatim from headscale docs)

**Web auth:**
1. ⋮ (upper-right) → **Accounts**
2. kebab (three dots) → **Use an alternate server**
3. Enter server URL (e.g. `https://headscale.example.com`), follow instructions.
4. Client connects automatically once registration completes; until then,
   nothing visible in server logs.

**Pre-authenticated key (our case):**
1. ⋮ → **Accounts** → kebab → **Use an alternate server** → `https://vpn.athanor.fyi`.
   If login prompts open, **close them and continue**.
2. ⋮ → **Accounts** → kebab → **Use an auth key**.
3. Paste the preauthkey generated from headscale.
4. If needed, tap **Log in** on the main screen.

**Critical distinction:** the main-screen **Log in** button alone uses the
default coordination server (`controlplane.tailscale.com`) and redirects to
tailscale.com. It is NOT where the preauthkey goes. That was the observed bug
on 2026-11-23: pressing it sent the user to the official Tailscale site while
our server saw zero `/machine/register`.

## Observed in our lane (2026-11-23, ADB)

- Device: Honor X6a Plus, ADB serial `AK7BCP4304403385`, IP `192.168.100.158`.
- WiFi SSID `Sernet_Fibra_Marco` — a network outside the homelab LAN, so DNS
  resolves `vpn.athanor.fyi → 104.21.79.148` (CF anycast), not Blocky.
- `curl -sk https://vpn.athanor.fyi/health` from the device → **200** (tunnel
  and HAProxy TLS front verified from the phone itself).
- Tailscale Android 1.104.7 had been updated 2026-11-22 17:50 and was left
  `enabled=0` (disabled) — fixed via `adb shell pm enable com.tailscale.ipn`.
- With the app running, `tailscale0` was absent and no `/machine/register`
  reached headscale: consistent with the login button pointing at the wrong
  server, not with a network or TLS failure.

## Open items

- Complete the `Use an alternate server` → `Use an auth key` flow on the device
  (human taps; Android requires interactive VPN consent, not grantable via ADB).
- Verify by effect: `/machine/register` in headscale logs + node 5 `online`.
- Consider the `LoginURL` system policy if device management becomes available
  (would remove the manual server-entry step) — out of scope for this fix.
