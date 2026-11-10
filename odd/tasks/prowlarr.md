# ODD: feat/prowlarr — L2 indexer SSOT (analyze first, then implement)

Status: Active. Branch: `feat/prowlarr` (base `forgejo/main`, fresh).
Lane: `k3d-local-dev` — namespace+CNP+storage only; Prowlarr gets NO HTTPRoute
(Tailnet-only per constraint 6). No live pre-merge access from worktree.
TDD: disabled (manifests/shell/docs; verify by effect, never invent RED).
Delivery: `ask-on-risk`.
Worktree: `~/workspaces/homelab.feat-prowlarr`. Read this file until `## Log`
before any work.

## Specs

- S1 (foundation scope, verbatim `arr-stack-first-deployment.md:110`):
  "Second flow `arr-stack baseline deploy` installs only
  `gluetun + qbittorrent + prowlarr + one *arr` (music-first: Lidarr) +
  one consumer (Navidrome) against the 7 decisions above."
  Note: music-first is STALE there; movies-first (Radarr) is DECIDED. Prowlarr
  itself is unaffected by that dispute.
- S2 (user verbatim 2026-11-10): "crea el worktree y commitea el ODD para
  analizar prowlarr en sesion fresca ahora, no en esta".
- S3 (L0.5 DECIDED 2026-11-10): single `media` namespace for the whole family.
  Prowlarr lives in `media`. See `docs/guides/arr-stack-storage-strategy.md`.
- S4 (L2 invariants): Prowlarr is the tracker/indexer SSOT, Sync Level
  `Add and Remove Only`. Prowlarr does NOT sync download clients — qBit is
  configured per *arr later, so end-to-end grab is NOT proven in L2.
  Prowlarr mounts NO `/data`; its sqlite goes on `longhorn-strict-local`.
- S5 (secrets): values never in git. Prowlarr API key + indexer keys go via
  contract entry (human applies with `secret-contract-proposal`) →
  `mise run bao:converge` → `ExternalSecret` → `bao:audit --live`.
- S6 (explicit NON-goals for this slice): NO Jackett as base (Prowlarr is the
  SSOT; Generic Torznab only if a private tracker is missing), NO qbit_manage
  here (L1.5 before first VPN burn), NO download-client wiring (per-*arr),
  NO HTTPRoute (Tailnet-only), NO `/data` mount.

## Tasks

- [ ] T1 — Analyze (ACTIVE for fresh session, read-only, no manifests):
  census Prowlarr image/chart options and resolve vehicle per ADR-113
  (vendor chart → native, else bjw-s app-template ≥5.3.0 pin);
  list indexer egress domains the CNP must allow (open question — record
  unknowns, do not invent); shape the secret contract (API key + which
  indexer keys, names/refs only); size sqlite on strict-local; confirm
  placement in `media` ns with UID:GID 568:568. Output: findings + refined
  T2–T5 plan written into this doc. Checks: evidence is path:line only.
- [ ] T2 — Namespace + labels + CNP (pending, refine after T1): baseline
  enforce, no gateway label, default-deny + world-egress only to decided
  indexer domains + DNS inherited, metrics scrape label. Checks: L1 signal,
  L2/L3 kubeconform, values-subset GATE.
- [ ] T3 — sqlite PVC + HelmRelease app-template (pending): Recreate single
  controller, extraSelectorLabels (ADR-085 A), pinned images, probes on real
  endpoints. Checks: helm template vs pin schema clean, L1–L3 green.
- [ ] T4 — Secret contract proposal (pending): `ExternalSecret` names/refs
  only; human applies contract + converge + audit --live.
- [ ] T5 — Verify by effect + PR (pending): render/schema/gate evidence;
  live curl deferred post-merge per lane rules; push needs human unlock.

## Checks applicable to every task

`scripts/validate-kustomize.sh` (L1) → `scripts/validate-kubeconform.sh`
(L2/L3) → `check-values-subset.sh` GATE (no `networkpolicies` key) →
`check-adr.sh` only if `docs/adr/**` touched. No `Co-Authored-By`, every
commit `git commit -S -s`.

## References (read before writing manifests)

- `odd/tasks/arr-stack-first-deployment.md` (7 constraints; 5 UNDECIDED VPN,
  7 UNDECIDED overlays/pinning — resolve only what L2 needs)
- `docs/guides/arr-stack-storage-strategy.md` + ADR-114 (single /data,
  longhorn-media-retain, L0.5 single `media` ns)
- `.agents/skills/arr-movies-series/SKILL.md` (L2+L3a invariants)
- `docs/conventions/chart-vehicle.md` + ADR-113 (vehicle doctrine)

## Log

- L1 — User verbatim (2026-11-10): "crea el worktree y commitea el ODD para
  analizar prowlarr en sesion fresca ahora, no en esta, hago 'wt switch' y
  listo". Context: L0.5 just DECIDED (single `media` ns, recorded in strategy
  doc + foundation constraint 1); feat/qbittorrent-server merged in #356 and
  its agent told to stand down; storage decision closed in ADR-114 (Proposed).
  Scope authorized: this doc as commit #1; T1 analysis in a fresh session;
  no implementation, no push until T1 findings land.
