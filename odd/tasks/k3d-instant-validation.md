# K3D Instant Validation — 3-lane standard for parallel worktrees

Branch `feat/k3d` (from verified `forgejo/main` @9556f509, private, no upstream). Delivery: stacked-PR or single-PR per Forecast. Test runner: n/a for docs/skill slices; mechanical checks only.
Status: Active (execution in this branch). Date: 2026-10-27.

## Problem

The merged disposable loop (`k3d-local-dev` v1.1 + `mise/tasks/k3d/{up,validate,down,loop}`) is proven to stage 3 green ×2 loops with 2 known platform connectivity failures (L31-L32 of `k3d-agentic-testing-infrastructure.md`), but it is a single heavy lane (~8-12 min, ~70% connectivity test). Parallel agents/worktrees need a faster standard: local static for docs/values, instant bare k3s per worktree for apps, disposable-full only for CNP/network/Flux-structure, live only post-merge single-writer.

## Specs

- **S1** Q1 "no tocar el cluster" = cero mutación (lecturas + dry-run=server OK; apply/reconcile/delete prohibidos).
- **S2** Q2 lane instant = un k3d efímero por worktree (slug del branch); compartido+namespaces rechazado para plataforma (recursos cluster-scoped + Cilium).
- **S3** Q3 socket rootful = daemon persistente en path distinto (revierte L14); documentar como ADR nuevo con análisis de threat model single-user-uid.
- **S4** Q4 routing por clase = regla (docs/valores→L2-L3 local; app→instant k3s pelado; CNP/red/Flux-structure→disposable-full; live solo post-merge single-writer).
- **S5** Instant lane runs k3s with flannel default and NO Cilium (owner vote: "Flannel default"). Pod networking works, `dry-run=server` + smoke probes valid; ~30s extra per cluster vs no-CNI. Rationale: no-CNI kills `exec`/probes, leaving a blind lane.
- **S6** Disposable-full runs the full `cilium connectivity test`; the 2 known platform failures (`no-policies/pod-to-hostport` exit 7 → 10.89.0.3:4000; `allow-all-except-world/pod-to-service` timeout) stay informational. Gate = stage-3 CNP dry-run green. Upstream: `cilium/cilium#41979`, `cilium-cli#399`.
- **S7** Router executor = coordinator with path/kind globs in the skills (zero new code); script pre-check deferred until ≥2 real misroutes. Single-writer live = convention + gate rows in `k3d-local-dev` + `worktrunk-tea-flow` + AGENTS.md boundary (owner: "convencion+skill, de acuerdo"); lockfile deferred until an incident proves need.
- **S8** Per-run human socket gate ELIMINATED (owner: "eliminamos el human gate y dejamos el socket persistente"). Rootful daemon is a persistently-installed unit on a distinct path, started manually per validation session (never per-loop, never enable-at-boot, never TCP). Authorization moves to: (a) session/worktree authorization (human creates worktree, authorizes session); (b) kubeconfig guard S4(b)/L16 (validate aborts when the dedicated kubeconfig is missing, never prod-default); (c) live single-writer convention. Privileged host commands (`sudo rc-service` / `systemctl start`) stay human-executed; the agent never runs sudo (L25 doas finding stands). Parallelism ceiling: N=3 concurrent instant clusters.

## Tasks

- T0 [x] (9c4eb33a) Status headers on both k3d ODD docs (this doc: Active + Date; `k3d-agentic-testing-infrastructure.md`: Closed + Date + Superseded-by). Route: inline (2 header-only edits, no behavior). Commit: with the plan (this slice).
- T1 [x] S4+S7 — Codify lane routing as rule in `k3d-local-dev` Decision Gates + `worktrunk-tea-flow` gate row (docs/values→L2-L3 local; app→instant; CNP/net/Flux-structure→disposable-full; live post-merge only; coordinator classifies per diff, records `lane:` in feature doc). Route: delegated direct (mapping trigger: 4+ files — 2 skills + conventions + AGENTS.md). Commit: `docs(k3d): codify 3-lane routing rule`.
- T2 [x] S2+S5 — Add instant lane: bare-k3s per-worktree cluster (slug ≤32, dedicated kubeconfig, flannel default, NO cilium/flux bootstrap; `kubectl apply --dry-run=server` + `kubeconform`). New `mise/tasks/k3d/instant` or `--bare` flag on `up` + skill section. Route: delegated writer (writer trigger: 2 non-trivial files — task script + skill). Commit: `feat(k3d): add instant bare-k3s lane per worktree`.
- T3 [x] S1+S6 — Harden disposable-full: keep kubeconfig guard S4(b)/L16 + loop-trap (always `down`, propagate validate exit); add anti-typo prelude (class L32: derive KUBECONFIG from slug path, echo-verify before run, abort on glob-fail/empty) + document full-informativo connectivity posture. Route: delegated writer (writer trigger: `validate`+`loop`+skill). Commit: `fix(k3d): anti-typo prelude, informational connectivity gate`.
- T4 [x] S3+S8 — Land ADR-099 (Appendix A body → `docs/adr/099-persistent-rootful-socket-k3d-validation.md` + INDEX row + bidirectional links per ADR-053 §2) + persistent rootful unit (OpenRC manual service + systemd variant, `root:aner 0770`, `--time 0`, no TCP, never enable-at-boot). Route: inline (1 ADR file + INDEX row + unit text; no mapping trigger). Commit: `docs(adr): persistent rootful socket for k3d validation`.
- T5 [x] S2+S8 — Parallelism + single-writer (convention rows landed; ceiling experiment pending-human, see L11).
- T6 [ ] S1-S8 — Close: fresh-session review DONE 2026-10-27 (FIX ROUND: NO, see L13) + `tea` PR #173 (open, draft/WIP, body refreshed to 099); merge unblocked since L14 (run 343 green 11/11); needs human `--ready` + merge via `tea`; daemon state verified (no `.k3d-*` residue, dry-run only); commits per task recorded in PR body. Route: inline coordinator. Commit: none (merge via `tea`, never `wt merge`).

## Forecast

~250-350 authored lines (2 task scripts touched + 2 skills + 1 ADR + conventions deltas; generated files excluded). Strategy: `ask-on-risk` (default); if forecast or running count exceeds ~400, slice T2/T3 as stacked PRs parent-first.

## Checks

- `mise run k3d:up --dry-run` + `mise run k3d:validate --dry-run` (wiring, no daemon).
- `bash -n` + `shellcheck -S warning` on every touched task script.
- Slug derive identical `up==down==validate==instant`; dedicated kubeconfig refusal when missing (S4(b)).
- `scripts/check-base-integrity.sh --base forgejo/main --all`; `scripts/check-adr.sh` after T4.
- Live lanes (instant/disposable-full) human-gated only; never in CI auto-step.

## Appendix A — ADR-099 draft (T4 lands this as `docs/adr/099-*.md`, Status: Proposed)

```markdown
# ADR-099: Persistent Rootful Podman Socket for K3D Validation (Distinct Path)

Status: Proposed. Reverses TIL L14 (ephemeral per-run daemon).

Context: OpenRC host without cgroup delegation; k3d entrypoint cgroupv2 helper + kubelet need subcgroup creation (Hallazgo T3.4). L16/L32 were kubeconfig-guard failures, not socket-persistence failures — category error to conflate. Per-run human socket gate was the biggest speed friction for parallel agents/worktrees.

Decision: rootful Podman daemon as a persistently-INSTALLED unit on `/run/podman-rootful/podman.sock` (`root:aner 0770`, `--time 0`, no TCP), started manually per validation session (never per-loop, never enable-at-boot). Daily driver stays rootless (Forgejo runners mount the user socket; moving CI to rootful is explicitly rejected). Per-run human gate removed; authorization = session/worktree grant + kubeconfig guard + single-writer convention.

Threat model (single-user-uid): agents run as `aner` uid; a unix-socket rootful daemon = effective root for the socket holder. On this single-user box the holder already owns the uid that can `doas`, so marginal privilege added ≈ 0. Containment = socket path separation (never default `DOCKER_HOST`), no TCP, trusted images only (prod pins: k3s v1.34.5-k3s1, cilium 1.20.3), always-`down` (list-empty verify).

Alternatives: (a) persistent cgroup leaf delegation — least privilege, unverified here, fragile across boots; (b) custom entrypoint skipping helper — unsupported by k3d; (c) kind/direct k3s — same kubelet cgroup wall, no parity win.

Consequences: per-run gate friction gone; privileged start/stop stays human-executed; revisit post-Arch/systemd-migration (native delegation may retire rootful — decide on evidence of one green rootless loop).
```

INDEX row (T4 adds under Conventions/IaC or Security): `| [099](099-persistent-rootful-socket-k3d-validation.md) | Persistent Rootful Socket for K3D Validation | Proposed | Reverses TIL L14; per-run gate removed |`.

## Appendix B — Experiments (human-gated, no prod)

1. **Parallelism ceiling:** N=1/2/3 concurrent instant clusters (distinct slugs, heated daemon storage). Measure wall-time, port-map collisions, podman CPU/storage contention. Success: 3 parallel instant lanes <5 min each, zero cross-slug leakage (`k3d cluster list` isolation + kubeconfig separation).
2. **Per-test selection (informational only):** `cilium connectivity test --test <name>` passthrough for the 2 known platform failures; default stays full suite per S6. Confirm skip-list keeps stage-3 CNP dry-run as the gate.
3. **Anti-typo prelude (class L32):** launcher derives KUBECONFIG from slug path (never `="$KUBECONFIG"` self-export), echoes both vars + `ls -l` socket before run, aborts on glob-fail/empty. Replay L32 typo in `--dry-run`, prove refusal.
4. **Lock-vs-convention falsifier:** attempt one bypass of the convention gate in dry-run (e.g. live pre-merge from a second worktree); if any path survives, T5 escalates to lockfile.

## Log

- L1 (owner, verbatim, 2026-10-27): Q1 "no tocar el cluster" = cero mutación (lecturas + dry-run=server OK; apply/reconcile/delete prohibidos).
- L2 (owner, verbatim, 2026-10-27): Q2 lane instant = un k3d efímero por worktree (slug del branch); compartido+namespaces rechazado para plataforma (recursos cluster-scoped + Cilium).
- L3 (owner, verbatim, 2026-10-27): Q3 socket rootful = daemon persistente en path distinto (revierte L14); documentar como ADR nuevo con análisis de threat model single-user-uid.
- L4 (owner, verbatim, 2026-10-27): Q4 routing por clase = regla (docs/valores→L2-L3 local; app→instant k3s pelado; CNP/red/Flux-structure→disposable-full; live solo post-merge single-writer).
- L5 (owner, verbatim, 2026-10-27): "dale, hagamos esa ronda cortga".
- L6 (owner, verbatim, 2026-10-27): "repeti la de netwrokign, aprete flannel sin querer. No vi las otras opcioens" → re-asked, confirmed "Flannel default".
- L7 (owner, verbatim, 2026-10-27): "entonces, eliminamos el human gate y dejamos el socket persistente? eso es para ADR, tenes el body y contenido para esa .md file?"
- L8 (owner, verbatim, 2026-10-27): "Q4: perfecto, convencion+skill, de acuerdo."
- L9 (owner, verbatim, 2026-10-27): "estoy de acuerdo en todo, y el worktree ya esta creado, asi que hace 'cd' y commiteá el ODD, yo lo ejecuto en sesion fresca ahi, no aca" → this commit (plan only, no push).
- L10 (evidence, 2026-10-27): T0 done — 9c4eb33a adds Status/Date/Superseded-by headers to both k3d ODD docs (old: Closed + Superseded-by; new: Active + Date + T0).
- L11 (pending-human, 2026-10-27): T5 ceiling experiment NOT run in-session — live cluster lifecycles need human authorization (AGENTS.md) and the rootful daemon start is human-executed (ADR-099). Protocol for the human run: heated daemon → N=1/2/3 concurrent `mise run k3d:instant` from distinct worktrees (distinct slugs) → record wall-time per cluster + `k3d cluster list` isolation + kubeconfig separation; success = 3 parallel instant lanes <5 min each, zero cross-slug leakage. Convention rows (single-writer live + N=3 ceiling) are landed in AGENTS.md + both skills without waiting for the experiment.
- L12 (decision, 2026-10-27): owner doesn't care about ADR numbering — renumber own ADR 098→099 inline (open PR #169 also claims 098; 099 verified free on `forgejo/main`); 098 left for #169, no coordination needed.
- L13 (evidence, 2026-10-27): fresh-session review of PR #173 done in this session — FIX ROUND: NO (diff/hygiene/dry-run-checks/S#-coverage all green; T5-experiment correctly pending-human per L11). CI red is systemic infra, not the diff: runs 335-340 (gateway, conventions, TIL, tea-login, k3d x2) all fail in the same window; all 11 jobs die in ~1s each on both SHAs (0552707a, b2c3ba7c); checkout is vendored in-tree; local gates green (`check-adr.sh` PASS 7/7, `check-base-integrity.sh` PASS). Next: runner-side fix + rerun, then human ready/merge.
- L14 (evidence, 2026-10-27): runner fixed + CI green. Root cause: stale `auth.json` (2026-10-19) — pulls of `forgejo.athanor.local/athanor/ci/*@sha256:*` rejected `unauthorized` after the :9443→:443 cutover; re-ran sanctioned `mise run podman-login` (KeePassXC PAT, nothing printed). Close+reopen retriggered run 343: 11/11 jobs success (~3 min). Merge unblocked: needs human `--ready` + `tea pr merge`.
- L15 (evidence, 2026-10-27): `podman login` writes the runtime file (`/run/user/1000/containers/auth.json`, tmpfs — gone on reboot), not `~/.config/containers/auth.json` (still stale 19-oct). Re-ran with `REGISTRY_AUTH_FILE=~/.config/containers/auth.json` so the fix survives reboots; manifest re-verified with no `unauthorized`. Jobs use the same socket/user, so both files now hold fresh creds.
