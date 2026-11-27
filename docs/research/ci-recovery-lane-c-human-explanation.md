# How I brought a dead CI pipeline back to life (without touching the broken part)

*Human-oriented companion to the LANE-C fix, 2026-11-07. Technical evidence:
`odd/tasks/gateway-envoy-repair.md` L43, commits `7b413b6e` + `c3b1203c`.
Written for non-infrastructure readers (recruiters, hiring managers).*

## The situation, in one paragraph

My home lab runs its own code forge (Forgejo) with an automated CI pipeline:
every change gets checked by 13 automated jobs. One morning, all of them were
stuck. The jobs never even started — each one timed out after ~2 minutes trying
to download the code it was supposed to check. Nothing about the applications
was broken; the pipeline couldn't reach its own front door.

## Why the front door was unreachable

Traffic enters the cluster through a component called a *gateway* (think of it
as the building's main entrance, powered by a proxy called Envoy). A few days
earlier, that entrance had broken for a specific class of internal traffic:
requests born *inside* the cluster died silently at the gateway, while the
exact same requests from outside worked fine. The applications were healthy —
only that one path was dead, and fixing the path itself meant waiting on an
upstream open-source fix. So the question became: **can the pipeline do its
job without using the broken entrance?**

## The detective work (compressed)

1. **Ruled out the obvious server-side fix.** I read the Forgejo source code
   (v17.0.1) and proved there is no setting that changes the download URL it
   hands to CI runners. No knob to turn — confirmed by tracing the code path,
   not by guessing.
2. **Killed an attractive workaround with an experiment.** Rewriting the URL
   on the runner with a standard git feature looked promising until a 10-minute
   local test proved it silently drops authentication. Documented, discarded,
   never retried.
3. **Found the real mechanism by reading the runner's source.** The CI runner
   fetches its tasks from an address the *server* dictates, and only attaches
   its credentials when two configured addresses match *character for
   character*. That single sentence — verified in code — defined the entire
   solution space.
4. **Measured, didn't assume.** From each relevant vantage point (cluster pod,
   host machine, job container) I probed which addresses were actually
   reachable: the internal service address worked from everywhere except DNS
   resolution in one of the three spots. One numeric address satisfied all
   three constraints simultaneously.

## The fix

Two one-line configuration changes: point both the server's action-download
address and the runner's server address at the cluster-internal IP of the
Forgejo service. No new infrastructure, no firewall changes, no restarts of
anything except the two affected deployments, fully reversible in one line
each. I validated it the honest way — one real pipeline re-run against the
temporary live config — and watched all **13 jobs go green** before writing
anything permanent, then reverted the live experiment so production only
changes through the normal merge process.

## What this demonstrates

- **Evidence discipline:** every dead end was killed by a measurement or a
  code citation, and the log records what was tried, what refuted it, and
  what was deliberately not retried.
- **Systems thinking:** the fix works because it satisfies three constraints
  at once (pod networking, host networking, and a string-equality auth gate)
  — found by reading two codebases, not by tweaking knobs.
- **Operational restraint:** the broken component was left alone (upstream
  fix pending), the blast radius stayed at two config lines, and every live
  experiment was reverted the same session.

## Status and follow-ups

CI is green. Two follow-ups are recorded alongside the fix: re-pin the address
if the service is ever recreated, and revert both lines to the public URL once
the upstream gateway issue is resolved. The merge itself is a human decision,
as it should be.
