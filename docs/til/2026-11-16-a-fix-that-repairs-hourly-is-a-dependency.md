# A fix that repairs hourly for nine days is a dependency, not a fix

**Date:** 2026-11-16
**Context:** `cilium-pre-mangle-guard` (instance 2 of ADR-110), the 1-minute host
cron that keeps the transparent-socket mark rule first in `CILIUM_PRE_mangle`.

## The measurement

| Fact | Value |
| --- | --- |
| `/var/lib/cilium-pre-mangle-guard/repaired-total` | **226** in nine days (~1/hour), **236** on 2026-11-16 |
| `last-outcome` | `ok`, rewritten every minute |
| Series, gates, checks, tests reading either file | **zero** |

Read those numbers together: the guard does not sit there as insurance. It is
*exercised* about once an hour, because the Cilium agent rebuilds the chain it
patches. A workaround that repairs hourly has become part of the runtime.

## What that changes

Three things that looked like facts were really assumptions:

1. **"The fix is in place" is not a property you verify once.** It is a property
   that holds *between* losses. What you need is the loss rate, and the guard
   had been writing it down all along into a file nobody opened.
2. **"Alerts about repairs would be noise" was right, but for the wrong
   reason.** The baseline is ~1/hour, so any threshold near 1 is noise. The
   threshold has to come from the measured baseline — 10/hour, ten times it —
   and even then it is a *warning* about churn, not about breakage.
3. **Absence is the dangerous state, and it is invisible by construction.** A
   dead cron writes nothing. A deleted state dir exports nothing. Both look
   exactly like "no news", which is why the alert set needs `absent()` next to
   `stale`: without it, the only rules that could fire are the ones that need a
   series to exist.

## The design that came out of it

The guard publishes `metrics.prom` next to its own state; node-exporter reads it
through the host-root mount it already had (`--collector.textfile.directory`),
so the export adds no volume, no capability, no credential and no second process
on the node. `in_place` is exported as a number, because `UNREADABLE` must never
be reported as health — the exact false negative the guard exists to kill.

## Transferable rules

- When you write state to a file, **name who reads it**. If the answer is
  "nobody", you have a log, not a signal — and the counter might be the alarm you
  already own.
- Derive thresholds from the **measured** baseline, and write the number down
  next to the rule. An unwritten threshold gets tuned the first time it is
  inconvenient.
- For any scheduled producer, the alert set is at least three: **stale**
  (stopped running), **bad** (ran and reported failure), **absent** (nothing
  published at all).
