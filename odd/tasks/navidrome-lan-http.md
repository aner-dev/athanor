Objective: temporary LAN-only HTTP playback path to Navidrome plus the resolved mobile/desktop client decisions.
Branch: `feat/navidrome-lan-http` from `forgejo/main@825b79544`; delivery via Forgejo PR.
Status: Active. Date: 2026-11-22.
Lane: disposable-full (HTTPRoute/network change; the k3d L7 lane cannot exercise the HTTP surface, so L2/L3 + base integrity are the local proof and a post-merge live check from the phone is required).

## Specs

S1 "Ok, entonces si hay una contradicción, hagamos esa research. Hacer el multi-scouring research necesario para decidir tanto la aplicación mobile que vamos a usar como la desktop, ya que quiero empezar a escuchar música desde mi Navidrom server localmente en la PC, pero supongo que es mejor descargar una music player on top of that, en vez de usar Navidrom literalmente, ¿no? Directamente mejor dicho."
Check: the contradiction in `docs/guides/music-player-intent.md` (subtracks resume) is resolved against primary sources; one mobile client and one desktop client are recorded with evidence; the Web UI is explicitly assessed as transport vs admin.

S2 "2: Exacto. El workaround que proponía era exponerlo en HTTP LAN simplemente como una provision temporal y segura, no expuesta ni riesgosa. Antes de hacer el workflow de Headscale, VPN, server y mi celular."
Check: Navidrome gets an `http` listener on `internal-gateway` only, same hostname/backend as the existing HTTPS route, no external parent, no public DNS, no CNP widening, no auth bypass. Credentials-on-cleartext-WiFi and the MetalLB-VIP WiFi trap are documented as caveats. This lands before the Headscale/VPN workflow.

## Tasks

- [ ] T1 (S1) Record client verdicts in `docs/guides/music-player-intent.md` and `apps/media/navidrome/base/README.md` — inline, commit `docs(research)`.
- [ ] T2 (S2) Add `internal-gateway/http` parentRef to `apps/media/navidrome/base/networking/route-http.yaml` — inline, commit `feat(media)`.
- [ ] T3 (S1-S2) Run L2/L3 + base integrity + independent security verification; record commits and verdicts — inline, no separate commit unless findings require one.

## Log

L1 2026-11-22, verbatim operator request:
"Ok, entonces si hay una contradicción, hagamos esa research. Hacer el multi-scouring research necesario para decidir tanto la aplicación mobile que vamos a usar como la desktop, ya que quiero empezar a escuchar música desde mi Navidrom server localmente en la PC, pero supongo que es mejor descargar una music player on top of that, en vez de usar Navidrom literalmente, ¿no? Directamente mejor dicho.

2: Exacto. El workaround que proponía era exponerlo en HTTP LAN simplemente como una provision temporal y segura, no expuesta ni riesgosa. Antes de hacer el workflow de Headscale, VPN, server y mi celular."

L2 Research evidence (three read-only scouts, primary sources):
- Mobile: `subtracks` does NOT call Navidrome `savePlayQueue`/`getPlayQueue` (repo-wide source search, `SubsonicSource.kt`), but it persists `playback_cursor` every 15 s in Room (`PlaybackController.kt`, `QueueDao.kt`) and restores with `startPositionMs`. Therefore the pkm "cannot resume" claim is half right: no server-side queue sync, yes local resume. `Tempo` (upstream stale since 2025) and active fork `Tempus` (v4.32.0, 2026-11-11) implement both API directions; `Tempus` saves real position on pause/track-change/seek/timer. `Symfonium` declines Subsonic queue sync by design (`wont-implement`) but has local resume. Open-source candidates ship `network_security_config.xml` with `<certificates src="user" />`, so the Headscale Android private-CA blocker does NOT generalize to them.
- Desktop: Navidrome Web UI gapless is closed `not_planned` upstream (#745); queue state is browser-local (`playerReducer.js`), no native global media keys. `Supersonic` (v0.22.1, native Go/Fyne + MPV, 15-band EQ, bidirectional queue with local fallback) is the recommended transport; `Psysonic` is runner-up (Tauri/Rust, gapless, queue sync, but newer and feature-heavy); `Feishin` is no longer the equal recommendation for transport-only intent; `Aonsoku` gapless unresolved; `Sublime Music` end-of-maintenance.
- Verdicts: keep `subtracks` as mobile primary (reversible UX decision, no server-resume expectation); add `Supersonic` as desktop primary.

L3 LAN HTTP design evidence:
- `internal-gateway` already has an `http`/HTTP/80 listener with `allowedRoutes.from: All` (`infrastructure/controllers/core/networking/cilium/base/networking/gateways/internal/gateway-internal.yaml:17-20`).
- Jellyfin attaches both `websecure` and `http` parents on one hostname/backend (`apps/media/jellyfin/base/networking/route-http.yaml:35-50`), and Roku uses `http://jellyfin.athanor.local` because private CA validation fails (`docs/guides/arr-stack-standards.md:43`).
- Navidrome's existing CNP already admits `fromEntities: ingress` on 4533 and its ReferenceGrant already allows kube-system Gateway → media Service; no CNP/CIDR change is needed and adding a LAN CIDR would be wrong (Envoy sets the reserved `ingress` identity; the LAN CIDRGroup is stale at `192.168.1.0/24`).
- No external parent, no `*.athanor.fyi`, no tunnel rule. Caveats: credentials travel in cleartext on WiFi; the AP filters MetalLB VIP-bound SYNs, so a `kubectl port-forward --address <host-LAN-IP>` fallback may be needed for the first on-device proof; phone DNS must use Blocky `.242`.

L4 Evidence correction after opening the lane (the scout read the stale local `main`, not `forgejo/main`): the current base route already carries the Authelia **EDGE SPLIT** — `/` is ExternalAuth-gated and `/rest` + `/share` carry `RequestHeaderModifier` strips for `Remote-*` (`apps/media/navidrome/base/networking/route-http.yaml`), backed by `ND_EXTAUTH_TRUSTEDSOURCES=10.42.0.0/16` and `ND_EXTAUTH_USERHEADER=Remote-User` in `helm-release.yaml:130-133`. Adding the `http` parent therefore exposes the same rule set on port 80: native Subsonic clients still use the open, header-stripped `/rest`, the browser UI remains Authelia-gated, and no header trust is widened. The L3 statement "no auth bypass is needed" was incomplete; the precise claim is "no auth filter is added or removed, and the existing strip applies to both listeners".
