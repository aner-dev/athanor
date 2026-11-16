# A consumer flip needs a cutover order, not a merge

**Date:** 2026-11-16
**Context:** moving the pre-mangle guard's metrics artifact into its own
subdirectory, which meant changing **both** the producer's path and the path
node-exporter watches.

## What happened

The change is trivial in the diff: `$STATE_DIR/metrics.prom` becomes
`$STATE_DIR/textfile/metrics.prom`, and one flag follows it. But a deploy is not a
diff. Between the producer moving and the consumer following, the watched path has
either a **stale** file (if the producer moved first) or **nothing** (if the flag
moved first):

| Order | What the watched directory contains | Which alert fires |
| --- | --- | --- |
| producer first | a file that stopped advancing → **stale** | `GuardStopped` after **5 min** |
| consumer first | no file at all → **absent** | `GuardSeriesMissing` after **15 min** |

Choose by the tolerance of the alerts you already wrote: consumer first, because
15 minutes of slack beats 5. Then install the producer, and the window closes in
seconds.

**What actually happened:** the operator installed the producer first — the 5-minute
window. Absorbed by hand: copy the new artifact over the old path so the watched
file keeps advancing (`rm` then `cp`, because the old file was `root:root` and the
directory was user-owned), then merge, then reconcile, then delete the bridge.

## The part worth keeping

The absence rule **caught the cutover and then cleared itself**:

```
CiliumPreMangleGuardSeriesMissing / pending   (critical)
```

It never reached `firing`, so it never notified. That is not luck — it is what
`for: 15m` is for. A rule with `for: 1m` would have paged at 02:00 because a
maintenance window touched a file path.

## Transferable rules

- **When you move where a consumer looks, write the order down before merging**:
  what is the worst case in each direction, and which alert tolerance buys you the
  most slack.
- **Prefer the order whose worst case is the longest tolerance.** Staleness and
  absence are not equally urgent, so their `for:` values are the budget you spend.
- **A bridge can make the window disappear** when the target is a file on a host you
  can write to. Seed the destination from the live source, then let the producer
  take over — and remove the bridge, or the next person finds two artifacts and
  trusts the wrong one.
- **The absence rule earning its keep in production on day one** is the argument for
  writing it: not "absence is not health" as a slogan, but a cutover where the
  export path really did vanish for a minute and the alert was right about it, and
  quiet enough not to page.
