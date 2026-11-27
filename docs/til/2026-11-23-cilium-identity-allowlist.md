# Cilium identity allowlist decides whether a selector exists

## Context

A Cilium ingress rule was added for Longhorn instance-manager pods using the real pod label
`longhorn.io/component=instance-manager`. The YAML was valid, the rule was compiled into the
rustfs endpoint policy, and the pod really carried that label.

## Surprise

`cilium-config` restricts identity-relevant labels. `longhorn.io/*` was not in the allowlist, so
the source endpoint identity did not contain the label and the rule matched nothing. Hubble showed
`EGRESS ALLOWED` but `INGRESS DENIED`; host TCP probes still looked healthy. The namespace name was
identity-visible and became the narrowest selector that could work.

## What to do next time

Read `cilium-config` `labels` and `cilium endpoint get <id>` before authoring a selector. Prove the
flow from the failing consumer with Hubble; a host probe or a compiled rule is not evidence.
Evidence: `docs/research/postmortem-2026-11-23-romm-restore-drill.md`.
