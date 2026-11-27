# Vaultwarden mobile integration — requirements and recorded state

Status: **DEFERRED — post-headscale fix setup operation** (operator decision,
2026-11-24). Do not start this slice until the headscale/tailnet fix is complete
and the phone node `honor-x6a-plus` (node 5) reports `Connected` with the
`192.168.100.0/24` route accepted. Mobile is not a Vaultwarden defect: it is
blocked by tailnet enrollment and by a phone-trusted TLS origin, neither of
which is in place. A public route remains unauthorized (ADR-134).

The rest of this document records the requirements for that later operation.
No cluster, no kubectl, no phone enrollment and no secret value belong to this
slice. The edge/network tests in `odd/vaultwarden/testing-plan.md` are all
**PENDING**. Exposure is ADR-134 Option A: internal-only `*.athanor.local`,
no public route.

## What the Bitwarden mobile client actually needs

1. **A reachable internal hostname over the tailnet.** The client must dial a
   stable HTTPS origin (the planned `https://vaultwarden.athanor.local`) from
   wherever the phone is. Off-LAN that means the Headscale tailnet plus an
   approved, *accepted* subnet route for `192.168.100.0/24` to reach the
   internal gateway VIP, and DNS that resolves the `.athanor.local` name.
   Enrollment alone is not access: `docs/guides/tailscale-usage.md` §Subnet
   routes records the three separate hops (advertise → approve → client
   `tailscale set --accept-routes`), and Blocky `.242` is the LAN resolver that
   knows the split-horizon names. None of that is measured for Vaultwarden yet.

2. **TLS trust on the device.** Linux clients trust the internal CA distributed
   by trust-manager; Android does **not** trust user-installed CAs (upstream
   tailscale#8085), which is why the phone cannot use a private-CA `.local`
   certificate for the Tailscale control plane either
   (`docs/guides/tailscale-usage.md:40`). A mobile path therefore needs a
   certificate the phone already trusts, not merely a correct SAN. No new
   public certificate or external Vaultwarden route is authorized here; this is
   an open design constraint, not a solved one.

3. **Login is not unlock.** *Login* establishes the account/session with the
   server (master password, plus any server-side second factor) and allows
   sync. *Unlock* only decrypts the already-cached vault on that device with
   the master password or a device-local PIN/biometric. After a successful
   login the app can unlock and read its local cache while offline; a new
   device, a wiped app or an expired session requires login again. The two
   must never be collapsed into "the app stays logged in".

4. **PIN and offline cache are local conveniences.** The PIN gates the local
   unlock; it does not replace the master password on first login or on a new
   device, and it is not a server credential. The offline cache is an encrypted
   local copy that permits reads and queued edits until sync resumes. It is not
   a backup of the server: server-side state and its backup lane are a separate
   concern owned by the workload/storage slices.

5. **The edge filter is browser-only.** ADR-134 Option A protects the web UI
   with an Authelia `ExternalAuth` filter. Bitwarden native clients speak the
   app API and cannot complete an interactive redirect, so they are **not**
   covered by that filter. This slice opens no unfiltered `/api` lane and
   registers no OIDC client; a native-client path is a separate decision. The
   honest reading is "the browser web vault is gated", not "the vault is gated
   on every client".

## Recorded current state — do not read as fixed

Last reconciled 2026-11-21 from the headscale lane peer message (correlation `8dfaefc06d63ca5327749213cca73302`, describing 2026-11-20 ~14:17Z). This slice performed no live read.

| Item | Recorded evidence | Consequence for mobile today |
|------|-------------------|------------------------------|
| Phone node `honor-x6a-plus` (node 5, `100.64.0.4`) is **offline** | `.agents/skills/tailscale-enroll/SKILL.md:31`; `odd/tasks/headscale-setup.md` L11 records that it was once online and passed the exit-node test, then went offline. No live node census was run in this slice | There is no measured tailnet hop from the phone to the cluster. Any "works on mobile" claim would be inference, not evidence |
| `tailscale serve` path is **HTTP-only** in the recorded context | Pattern recorded in `docs/til/2026-10-29-tailscale-android-silent-death-cilium-edge.md:100` (bind to localhost + `tailscale serve`, never to a tailnet IP in userspace mode) | It is a test transport workaround, not a TLS-trusted `https://vaultwarden.athanor.local` path for the Bitwarden app. It does not satisfy requirement 2 |
| Android ignores user CAs | `docs/guides/tailscale-usage.md:40` | A `.local` name with the internal private CA cannot work on the phone; do not propose it as the mobile fix |
| `adb reverse` is a **localhost-only** workaround | `.agents/skills/phone-node/SKILL.md:58,75` (phone port → PC port, never a clearnet bind; verify from the phone side) | It can carry a temporary probe through a USB/WiFi debug lane, but it gives the app neither a reachable internal hostname nor a tailnet path. It is not mobile integration |
| Blocky MagicDNS mirror still points at the superseded node | `infrastructure/controllers/extended/networking/blocky/base/config.yaml:116` maps `honor-x6a-plus.ts.athanor.fyi` → `100.64.0.3`, while the current node is `.4` (offline) | Stale static DNS is a separate drift in another surface; it was **not** edited here. Correcting it needs its own scoped slice and a live node census |
| Control-plane is GREEN; phone is not connected | Authoritative current state: `odd/tasks/vpn-fyi-road.md` L2-L7 (PR #727 cloudflared → headscale:8080 direct; PR #735 public DERP map), `docs/guides/tailscale-usage.md`, `odd/tasks/headscale-setup.md`, `.agents/skills/tailscale-enroll/SKILL.md` (Android re-enroll recipe, PR #740, now on main), `.agents/skills/headscale-operator/SKILL.md`. Peer check: hackertarget CF-RAY CDG `200` on `/` and `/health`; DERP map verified on node 01 (`tailscale debug netmap`: 29 regions incl. public nyc/sea/sao/ams + embedded 999) | Registration and DERP are fixed; node 5 is still offline and re-enroll is in progress. Do not report "the tailnet is fixed" or claim a phone→cluster path until node 5 reads `Connected` |

## What remains PENDING

- `odd/vaultwarden/testing-plan.md` M2/M1: browser `302`/`200` at the edge on
  the disposable k3d lane — no live result exists.
- `odd/vaultwarden/testing-plan.md` M3: app-native `401`, which is the closest
  server-side proof a mobile client would rely on; still PENDING.
- `odd/vaultwarden/testing-plan.md` M8: DNS resolution of the new hostname.
- Headscale `odd/tasks/headscale-setup.md` T2/T3 and the `vpn-fyi-road` road
  test: node 5 (`honor-x6a-plus`, `100.64.0.4`) was offline at 2026-11-20
  ~14:17Z, last seen 2026-11-02 19:57:53. The human is doing the in-app
  re-enroll against `https://vpn.athanor.fyi`. Gate before any claim:
  `headscale nodes list` shows node 5 `Connected`, then routes accepted and a
  `tailscale ping`/road effect test. Until then no mobile path is claimed.
- A decision on a TLS-trusted, tailnet-reachable origin and on whether native
  API clients get a separate lane. Neither is authored by this slice.

## Non-goals

No public Vaultwarden route or tunnel ingress; no tailnet repair in this
worktree; no OIDC client, no unfiltered API lane, no secret values, no live
probe and no claim that mobile sync works.
