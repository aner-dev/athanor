# Handoff: navidrome-lan-http implementation

Feature doc: `odd/tasks/navidrome-lan-http.md` (S1-S2).
Branch: `feat/navidrome-lan-http`, base `forgejo/main@825b79544`.
Worktree: `~/workspaces/homelab.feat-navidrome-lan-http`.

## T1 — client verdicts (S1)

Files: `docs/guides/music-player-intent.md`, `apps/media/navidrome/base/README.md`.
Outcome: subtracks remains mobile primary with local-only resume explicitly separated from server-side queue sync; Supersonic is desktop primary, Psysonic runner-up; Web UI is admin/browse only. The old "subtracks does not resume" ban is marked stale.

## T2 — temporary LAN HTTP listener (S2)

File: `apps/media/navidrome/base/networking/route-http.yaml`.
Diff: adds `internal-gateway/http` as a second parent alongside `websecure`; same hostname `navidrome.athanor.local` and backend `navidrome:4533`; no `timeouts:` block; no external parent; no CNP, ReferenceGrant, DNS, ExternalAuth or RequestHeaderModifier change. The existing `/` ExternalAuth and `/rest`+`/share` Remote-* strips are per-rule and therefore apply on both listeners.

## T3 — gates and verification (S1-S2)

- `scripts/validate-kustomize.sh apps/media/navidrome` — PASS: 4 | FAIL: 0.
- `scripts/validate-kubeconform.sh apps/media/navidrome` — 15 resources, Valid: 15, Invalid: 0, Errors: 0.
- `scripts/check-base-integrity.sh --base forgejo/main --all` — PASS (ancestry, tree drift, 2 ahead / 0 behind).
- `scripts/check-odd-plan.sh odd/tasks/navidrome-lan-http.md` — PASS 1 | FAIL 0 after the plan shape was corrected.
- `scripts/check-gateway-l7-map.py` — known-red baseline: `FAIL new=18 missing=0 changed=2` on both `forgejo/main@825b79544` and this branch. `media/navidrome` was already NEW on the base; the branch only changes its parents from `websecure` to `http,websecure`. Differential run in a throwaway detached worktree under `mktemp -d`, removed afterwards.
- Security verification: parent-inline. No exposed parent, no public hostname, no CNP/CIDR widening, no auth filter change; cleartext-on-WiFi and MetalLB-VIP reachability caveats documented in the feature doc Log. An independent `gentle-ai-verify` launch was rejected because the launch task lacked a supported `Risk: item N` declaration; it was not retried.

## Commits

- Pre-rebase (historical): `ea2e4fbca882c66994b3f0fda1842fa86ac4dca3` plan, `7813657f4dabda8b87877942a0ee4e21c85d418e` implementation.
- Post-rebase ancestors of the final head: `7ca119875` plan, `c424c168c` implementation.

## Not proven locally

No cluster access was used. Listener attachment, phone DNS via Blocky `.242`, and WiFi reachability of `.241:80` need a post-merge live check; the k3d L7 lane cannot exercise the HTTP surface. No push, PR, merge or worktree retirement has been performed.
