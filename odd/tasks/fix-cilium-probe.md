# ODD Fix: Cilium fatal on kernel 7.2 — CGroupSock FnSetRetval probe rejected

**Route:** gentle-orchestrator in a dedicated worktree (branch `fix/cilium-probe`, base = current `main` HEAD at launch). Parallel-safe: owns ONLY `infrastructure/controllers/core/networking/cilium/` (one pin bump max) + one new `docs/til/` file. Zero overlap with `feat/headscale`, `chore/pr-gate`, `feat/grafana` owned files — those tracks stay PARKED until this one turns tea green again.
**Authorized by:** user 2026-10-05 (live fatal + timeline evidence in main session; upstream `cilium/cilium#48016` + fleet hold precedent).
**Launch gate:** no L1→L4 gate on purpose — the patient IS the cluster (CNI down, DNS/Gateway/Forgejo down with it). Evidence before action, live-cluster proof IS the verification.
**TDD:** disabled. Verification = pod/network/DNS proof below, not tests.
**Delivery strategy:** 1–2 work-unit commits (pin bump if taken + TIL; TIL-only if kernel-hold path). Conventional commits only, no attribution.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (release notes, flux status, boot entries), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** diagnose → mitigate → document, NOTHING else. Explicitly OUT: Cilium values redesign (575-line HR untouched except the version pin), any other upgrade, touching parked tracks' files, forcing app reconciles (once CNI is back Flux reconciles on its own — observe, don't push). Manual `kubectl` allowed ONLY to restore/observe the reconciler (rollout status, logs, pod reads); every imperative command gets logged in the closing report — this is the documented GitOps exception for a down-CNI, not a habit. Secret values never printed.
**Reference:** upstream `cilium/cilium#48016` (kernel `b1f7f67b74c2e` arg validation landed 7.2-rc1; verdict: Cilium probe bug exposed, not kernel regression; scope 1.18–1.21.0-pre all fail on 7.2, fine on 7.1; fix `67c619c`, v1.20 backport `b73ca6e8d` merged 2026-08-28, AFTER v1.20.1 — VERIFY before trusting); fleet hold precedent (revert 7.2→7.1.10 and hold, lift on Cilium ≥ 1.20.2); `helmrelease-baseline` skill (CRD class untouched); `docs/guides/testing-and-validation.md` (L6-here-is-the-patient note).

## Step 0 — verify inputs (do NOT skip, all read-only)

1. Still broken the same way: `kubectl get ds cilium -n kube-system` (expect: 1 desired, agent CrashLoopBackOff); tail agent log (expected: `failed to probe helper` + `FnSetRetval` + `CGroupSock` + `R1 is not a scalar`).
2. Versions pinned in evidence: `uname -r` + node KERNEL-VERSION (known: `7.2.8-artix1-2`); live image (known: `v1.20.1`); chart pin `repository-oci.yaml:10` (known: `1.20.1`); pacman timeline (known: 7.1.9→7.2.7 on 09-29, →7.2.8 on 10-02; pod age 5d8h matches the 7.2 jump, NOT today's actions).
3. Reconciler state: flux pods + `flux get helmreleases` (know whether Flux can still reconcile — decides the A/B order below); `tea pr list` still failing (expected — this fix is what turns it green).
4. Boot/rollback inventory: `/boot` entries + `ls /var/cache/pacman/pkg/ | grep linux` (is a 7.1.y package/boot entry available for the hold path?).

If Step 0 shows cilium Running (self-healed) or a DIFFERENT fatal, STOP and report instead of executing a stale plan.

## A — confirm the fix version (do NOT bump blind)

1. Check upstream releases for the backport: is there a Cilium release ≥ 1.20.2 (or 1.21.x) whose notes contain `b73ca6e8d`/`67c619c` or reference #48016 as fixed? Record exact version + source URL.
2. Decision gate, exactly one path:
   - **Bump path** (preferred IF fixed release exists AND Flux is reconciling): pin bump `1.20.1` → fixed version in `repository-oci.yaml` ONLY. Commit: `fix(cilium): bump chart to <ver> for kernel 7.2 set_retval probe fix`. Then observe rollout (no manual helm).
   - **Hold path** (otherwise): NO repo change. Host op: downgrade `linux`+`linux-headers` to 7.1.y from pacman cache (or boot the 7.1 entry), hold (`IgnorePkg`), reboot into it. Single node = total outage window during reboot — say so in the report, don't hide it.

## B — verify the plane is back (the real acceptance)

1. `cilium-agent` 1/1 Running, stable 10 min, zero new CrashLoops; `kubectl get pods -n kube-system` all Ready (no more Unknown drift after one reconcile cycle).
2. DNS back: `dig +short forgejo.athanor.local` resolves; Gateway/LB VIPs respond; `tea pr list` SUCCEEDS (this is the gate that unparks `chore/pr-gate`, `feat/headscale`, `feat/grafana` — state it explicitly).
3. `scripts/check-adr.sh` PASS if any ADR file was touched (it shouldn't be — pin/TIL only).

## C — document so future-you doesn't re-pay this

1. New `docs/til/` entry: mechanism in 5 lines (probe invalid forever, 7.2 verifier enforces, fatal at startup), timeline (7.1.9→7.2.7 09-29 break, 7.2.8 10-02 no-fix), upstream refs (#48016, fix commits, scope list), hold-lift condition (`Cilium ≥ <verified-fixed-ver>` + kernel unhold procedure).
2. Commit TIL (with pin bump if bump path, else TIL-only): `docs(til): cilium 7.2 set_retval probe fatal and hold`.

## Acceptance criteria

- Cilium green + kube-system Ready + tea green (ordered, all three, not just the first).
- Repo diff is ONLY the version pin and/or the TIL (no values redesign, no parked-track files).
- Every manual `kubectl`/host command logged in the closing report with output.
- Follow-ups (NOT this task): unhold kernel once fixed Cilium is deployed + verified a full week; re-verify parked tracks' Step 0 baselines (they were recorded pre-outage); consider a kernel-minor pin policy only if a SECOND such break lands (one incident is a TIL, two is an ADR).
