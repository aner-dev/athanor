---
tags: [networking, dns, cilium]
---

# Upstream's favorite accept_local fix does not apply on this node

## Context

The upstream review for the dead ToFQDNs hop returned a strong favorite: family #48706/#46260, same signature (`src_valid_mark=1`, `accept_local=0`, EAI_AGAIN after redirect), fixed by `accept_local=1` alone on k3s single-node. Our node matched the signature exactly (69 `lxc*` at 0, `cilium_host`/`cilium_net` at 1), so Chain B0 tested it before the module trial: set all 69 to 1, run the identical canary (`rules.dns matchPattern:*` + manual job + 3.5 min measure + 60s `cilium monitor`), roll back to 0.

## Surprise

Still red: empty FQDN cache, same `EAI_AGAIN Try again`, job `Failed`, with the monitor showing only normal datapath noise (no drop, no proxy verdict for the pod) and the agent log window showing only monitor-queue-full self-noise from the capture itself. The favorite fix changed nothing here — and the run produced two byproducts worth more than the negative: (1) Flux did NOT revert the live CNP patch in either 3.5-min window, so future canaries are stable without touching Flux; (2) capturing `cilium monitor` on this busy single node saturates the agent's per-listener queue, so monitor evidence needs a filter (`--type drop|dns|proxy`) or it drowns the signal it came to catch.

## Next time

Match the signature, then still run the canary: a matching upstream family is a hypothesis, not a diagnosis. And capture monitor filtered from the start on a busy node — unfiltered `cilium monitor` is self-defeating evidence.

## Operator's words

Session ran B0 end-to-end with the human gating each `doas`: set 69, canary, measured, cleaned, rolled back to 0 verified. No footprint left live.
