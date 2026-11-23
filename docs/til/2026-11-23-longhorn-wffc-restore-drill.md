# WaitForFirstConsumer restore drills need the reader first

## Context

A ROMM restore drill created PVCs from local `longhorn-snap` snapshots on `longhorn-strict-local`,
then waited for them to reach `Bound` before creating reader pods.

## Surprise

The class uses `WaitForFirstConsumer`, so the PVCs stayed Pending with `WaitForFirstConsumer` events.
Creating the reader pod first made both PVCs provision and bind immediately. The same run also showed
that exact `568:568` ownership checks fail on legacy `0:568` entries; group 568 with uid 0 or 568 is
the robust contract.

## What to do next time

For restore drills: check binding mode, create the first consumer before waiting for Bound, and treat
`0:568` as advisory. Read `storageScheduled` and `storageReserved` before concluding a disk is full.
Evidence: `docs/research/postmortem-2026-11-23-romm-restore-drill.md`.
