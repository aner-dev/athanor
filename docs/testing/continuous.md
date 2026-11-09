# Continuous watchers

Workstation-cron watchers per
[watcher-scripts.md](../conventions/watcher-scripts.md): report-only polling
of external state the cluster cannot see. Rules: `--cron` quiet mode (silent
on steady state, loud only on transition or unreachable source), last-seen
state file under `${XDG_STATE_HOME:-~/.local/state}/<name>.state`, `NTFY_URL`
mandatory in `--cron` mode (exit 2 without it), push to an external sink so
the alert path does not share a failure domain with the thing watched.
Placement: workstation cron against the long-lived checkout, never a
worktree, never in-cluster. Watchers poll; they never do things.

## The two gateway-incident watchers

1. **skb / `kfree_skb` datapath watch** — node-level witness for the
   2026-11-04 proxy-return failure family (SYN arrives, pod SYN-ACKs, Envoy
   retries with a new sport; no drop verdict, reply-demux stall). Reports
   drop/free ratios the pod vantage cannot see.
2. **Gateway legs: VIP-without-SNI + hostnames** — probes the gateway legs
   per hostname (SNI) and the bare VIP, tracking which leg answers. Pod
   vantage cannot reach L7: pod→VIP:443 and pod→ClusterIP:443 return
   `000`/8s because L7 frontends live via TPROXY redirect on ingress `eth0`,
   a path pod traffic never traverses — which is why the in-cluster
   `VMProbe forgejo-ingress-probe` was reverted (PR #302) in favor of a
   node-level watcher or a `:9964` scrape.
