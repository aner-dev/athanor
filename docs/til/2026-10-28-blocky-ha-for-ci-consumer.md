# TIL: Scaling Blocky to 2 replicas for CI — infra follows the consumer

**Date:** 2026-10-28 · **Track:** ci-dns-blocky-ha (ADR-102)

## Context

Blocky ran 1 replica since forever: DNS is "light", one pod handles the
whole homelab easily, and nothing ever justified a second. Then CI started
dying ~25 %/job with `Could not resolve host` in ~1 s — and the chain ended
at Blocky: any single-pod blip (restart, rollout, LB handover) failed over
to Quad9, which NXDOMAINs the internal zone, killing the runner's pre-step
fetch where no workflow retry can reach.

## Surprise

The fix for CI reliability was not in CI at all: it was `replicas: 2` +
PDB on the DNS server. Nobody scaled Blocky for capacity — 10m CPU was
always enough — we scaled it because a *consumer* (the runner fetch) treats
any millisecond of unavailability as a definitive failure, via the
Quad9-poison path. Infra sizing followed the strictest consumer's failure
mode, not the average load.

## Next time

- When a consumer cannot retry (pre-step fetch, boot-time resolution), its
  DNS dependency needs HA even if the query rate is trivial. Ask "what
  happens during a 3-second resolver gap?" — if the answer is NXDOMAIN
  cached or a dead job, the resolver needs 2+ replicas + PDB regardless of
  load.
- Recorded in ADR-102; companion TIL (the poison mechanism):
  `2026-10-28-quad9-nxdomain-poison-internal-zone.md`.
