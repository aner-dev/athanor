# Feature: headscale-drill (T2 restore drill = VPS-migration rehearsal)

End-to-end drill on the authorized operator order (2026-10-29): prove the
headscale backup runbook recovers.

## Specs

- S1 Fresh bundle: in-pod WAL-safe `.backup` + integrity_check=ok + key
  copies (runbook steps 1-2).
- S2 Offsite: rage-encrypt to ADR-032 recipient, push to
  `s3://athanor-backups/headscale/`, pull back, decrypt, byte-identical
  (S3 legs are human: their rc; crypto verify by effect).
- S3 Outage: scale sts→0 → measure → scale→1 → nodes list + enrollment
  path healthy. RTO recorded.
- S4 Restore mechanics WITHOUT live risk: bundle restored into a SCRATCH
  PVC + sqlite opens + integrity ok + cleanup. Live-DB overwrite is
  explicitly OUT (needs a separate destructive order; tailnet holds
  enrollments we will not gamble for zero extra learning).
- S5 No push/PR/merge without explicit order (standing rule).

## Tasks

- [ ] T1 Fresh bundle + integrity (route: inline; kubectl exec/cp).
- [ ] T2 Encrypt (agent, public key) → human S3 push → human S3 pull →
  human decrypt+diff (route: handoff; agent never touches creds/keys).
- [ ] T3 Scale-to-0 outage + recovery + RTO (route: inline; authorized).
- [ ] T4 Scratch-volume restore proof + cleanup (route: inline).
- [ ] T5 Close: RTO + evidence + commit log (route: inline, no push).

## Log

- L1 operator: "autorizado, ejecutá de punta a punta" (2026-10-29) — full
  drill authorized. Scope guard (agent): live-DB overwrite excluded, see S4.
- L2 Preconditions met: substrate proven (backup Completed 100, target
  available:true); age ceremony ROUNDTRIP-OK (recipient age1awc8...,
  commit bb4a71b0); nodes enrolled (workstation-test .1, honor-x6a-plus-1
  .3 via LB .244).
- L3 DRILL COMPLETE 2026-10-29 ~15:30 -0300. T1: quiesced copy (no WAL
  files — clean SIGTERM close), integrity_check=ok, rage-encrypted 5266B.
  T2: S3 push+pull+decrypt, sha256 1b5a360f identical. T3: outage wall
  321s (t0 1793297992 → healthy 1793298313, ±60s; includes unhurried
  bundle work), mechanical RTO ~2min (resume→Running ~90s, control
  immediate: nodes list OK, workstation online, phone pong 521ms).
  T4: scratch restore byte-identical (d185fbce), remnants deleted.
  Findings: (a) TWO-reverter chain (operator CR→STS + Flux CR←git) — drill
  needs Flux suspend + CR scale; (b) distroless image blocks in-pod bundle
  (no sqlite3/tar) — quiesced-copy via temp pod is the procedure;
  (c) live-DB overwrite still excluded (separate order).
