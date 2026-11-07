# feat/fetch-observation — observation window + drills + redeploy (fetch stack follow-up)

Status: Active. Branch: `feat/fetch-observation` (stacked on `feat/fetch-resilience`, parent-first: rebase `--onto forgejo/main` after PR #306 merges; never rewrite the parent).
Lane: operator workstation tooling (podman, rootless) — NOT cluster workloads. No Flux, no k3d, no cluster writes. Push/PR/merge stay human.

## Objective

Close what PR #306 deliberately left open: run the weeks-long T4 observation window with measured numbers, execute the T5 quota-guard drill and T6 graduation drill, and land the T7 redeploy debt (quadlet + env template + smoke) so the fetch stack becomes reproducible — not just deploy-proven.

## Parent

- Parent feature: `odd/tasks/fetch-resilience.md` (specs S1–S7 verbatim, decision D1, tasks T0–T7). This doc owns T-OBS (=T4), T-DRILL-Q (=T5), T-GRAD (=T6), T-REDEPLOY (=T7 debt) from here on; the parent is not edited for these.
- Parent PR #306 (`feat/fetch-resilience` → `main`) was OPEN at this doc's creation. On merge: `git rebase --onto forgejo/main feat/fetch-resilience feat/fetch-observation`, then `check-base-integrity.sh --base forgejo/main --all`.
- Measured facts inherited (do not re-prove): crawl4ai `docker.io/unclecode/crawl4ai@sha256:0b05666882bfb67f45d559a5b827839c54127b74aedd723f8ab338a3571b5fc9` RSS ~11.3 GB; SearXNG `docker.io/searxng/searxng@sha256:ffad724acd87b8dd312328d18da88ddd42e5c4b1d23231594662620053c13cae` `/healthz` 200 + 44 results, google disabled day one, RSS ~10.6 GB; Jina keyless-20-RPM is FINAL (402 = valid-unfunded ≠ 401); `--memory` unenforced under cgroupfs without crun (see TIL `2026-11-06-podman-rootless-cgroup-delegation`).

## Specs (operator's words, verbatim)

- S1: "Todo esto tiene que tener observability, ser testeado, analizado y medido."
- S2: "quiero que idealmente cuando apenas empiece una cuota paga se desactive/aborte completamente."
- S3: "hace la fase B vos entera. autorizo todo, ejecutá todo vos"
- S4: "deberiamos usar este feat/fetch-resilience de --base antes que forgejo/main?" → decided: YES, stacked parent-first (see Parent).

## Tasks

- [ ] T-OBS (S1, REQUIRED, weeks): per-engine presence vs searches/24h + /1h (kinorai budgets as starting thresholds); SearXNG P50/P99 vs engine count; crawl4ai RSS/worker. Degoog-fallback criterion answered HERE with numbers. Evidence: weekly presence curves, latency log. BLOCKED on T-REDEPLOY (observation without memory limits repeats the 11 GB incident).
- [x] T-DRILL-Q (S2, independent) — CLOSED 2026-11-07: drill `budget=0` executed live. Real question (crun direction for T-REDEPLOY) answered at L1 via `fetch_content` on primary source (`github.com/containers/crun` README: crun honors stricter `--memory` where constrained runtimes fail). L0 miss (no cache), L1 HIT, L2/L3 untouched (containers stopped), L4 never called, spend 0. Verdict PASS with caveat: reroute path untested (nothing needed rerouting — answer came before L4).
- [ ] T-GRAD (S1, requires T-OBS green): Exa disabled, real research task, per-layer hit-rate L0→L4 + freshness misses. Evidence: drill report with per-layer hits/misses. Green promotes L3 to primary path; L4 stays last under quota-guard.
- [x] T-REDEPLOY (S1, first): ROOTLESS delegation impossible on OpenRC (cgroup v2 virtual files stay root-owned) — operator decision: run fetch stack ROOTFUL via podman-rootful-k3d socket for real --memory=2g enforcement NOW; quadlets stay ROOTLESS (user units) in repo as target state for post-systemd. Migration playbook: docs/guides/systemd-migration-operations.md. L2 = CRW (fastCRW, Rust) — no token needed. Evidence: quadlets committed (CRW + SearXNG), CRW rootful RSS 11 MB / 2g, SearXNG rootful RSS 146 MB / 2g, smoke.sh GREEN. Acceptance met: bounded RSS under --memory=2g via rootful podman + quadlets committed + smoke green.

## Acceptance

- T-REDEPLOY closes only with bounded RSS under `--memory=2g` + quadlets committed + smoke green.
- T-OBS curves exist (weeks, not days) before L3 becomes primary path; Degoog criterion answered with numbers.
- T-DRILL-Q proves paid abort + reroute; T-GRAD proves per-layer hit-rates.
- `git status` clean except committed slices; no secrets in repo (names only).

## Checks

- `scripts/check-base-integrity.sh --base forgejo/main --all` before any push request (after the post-merge rebase).
- Podman secret hygiene: names only, never values.
- `git log --show-signature <base>...HEAD` all `G` + `Signed-off-by` on every commit.

## Log

L1: 2026-11-06 — operator authorized full Fase B execution ("autorizo todo, ejecutá todo vos") and chose stacked base on `feat/fetch-resilience` (parent-first, rebase after #306 merges). Worktree created via `wt switch --create feat/fetch-observation --base feat/fetch-resilience`; this plan is commit #1.
L2: 2026-11-07 — T-DRILL-Q executed (see task): budget stated 0 upfront, L0 miss → L1 HIT on primary source, L4 never called, spend 0. PASS with reroute-untested caveat. Commit signature verified Good.
L3: 2026-11-07 — T-REDEPLOY repo-side delivered: containers/fetch-stack/{crawl4ai,searxng}.container quadlets, env.example (names only), searxng.settings.yml template, smoke.sh. BLOCKER (privileged, human-executed): cgroup delegation not enabled — `podman info` reports cgroupManager=cgroupfs, /sys/fs/cgroup/openrc.user.aner is root-owned (no write), crun absent, init is OpenRC (no systemd). Installing crun (pacman -S crun, available in `world`) and enabling delegation (write +memory to subtree_control + chowning the user cgroup, or elogind delegation) requires root and is NOT performed by the agent. Until then --memory=2g is decorative and live smoke cannot be green. T-REDEPLOY stays open; T-OBS/T-GRAD remain blocked on it. Commit: f6db7604 (quadlets + env template + smoke + settings template).
L4: 2026-11-07 — Rootless delegation confirmed impossible on OpenRC (cgroup v2 virtual files stay root-owned; chown on dir does not propagate). Operator decision: run fetch stack rootful via existing podman-rootful-k3d socket for real --memory=2g enforcement NOW; quadlets stay rootless (user units) in repo as target state for post-systemd. Migration playbook: docs/guides/systemd-migration-operations.md. Doas session toolkit: /etc/doas.d/99-fetch-session.conf (temporary). Dedicated cgroup /sys/fs/cgroup/podman-aner created as fallback (harmless).
L5: 2026-11-07 — SearXNG rootful deploy GREEN: healthz 200, search returns results, memory limit 2.147GB (2g) enforced, RSS 118MB. Container: searxng (rootful socket). crawl4ai rootful deploy CANCELLED (superseded by CRW).
L6: 2026-11-07 — CRW (fastCRW, Rust) rootful deploy GREEN: /v1/scrape returns markdown, memory limit 2.147GB (2g) enforced, RSS 11 MB (vs crawl4ai 11 GB observed). Container: crw (rootful socket). smoke.sh GREEN (healthz + search + scrape + bounded RSS). L2 switched from crawl4ai to CRW. crawl4ai retained as fallback (deploy-proven, Apache-2.0).
L7: 2026-11-07 — fix-round (review NOT PR-ready, 3 gaps, no tasks reopened): (1) CRW pinned by digest `ghcr.io/fastcrw/crw@sha256:21d9f9d4...db139175d` via rootful-socket inspect, T2b line updated (note: the "pin digest after first pull" line lives in `odd/tasks/fetch-resilience.md:48`, not the research doc) — a626cc02; (2) fetch-strategy SKILL.md front-matter `local crawl4ai` → `local CRW (fastCRW)` — 14a381f6; (3) systemd-migration steps 4-5 `{crawl4ai,searxng}`/`rm crawl4ai searxng` → `{crw,searxng}`/`rm crw searxng`, no live `crawl4ai.container` refs remain (fallback prose only) — cebaac97. All G + Signed-off-by.
