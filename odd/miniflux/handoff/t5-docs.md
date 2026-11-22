# T5 handoff — SSOT and research status

- SSOT N2/N4/N14 status lines updated from "decision/deployment pending" to the real state: manifests adopted in `feat/miniflux`, local gates green, push/PR and k3d validation blocked by Forgejo SSH.
- SSOT §4 gained an implementation-status row; §7 next step now names the network blocker and the resume condition.
- `docs/research/rss-reader-selection.md` gained §15 "Implementation status (feat/miniflux)" with commit identities, what is actually implemented, the three deferred gates (digest, Barman contract, Tor/leak proof), and the INCOMPLETE testing verdict.
- No live or anonymous behavior is claimed: gost HTTP CONNECT is fail-closed but exits the residential IP.
