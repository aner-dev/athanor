# Post-reconcile testing

Testing proves behavior after Flux reconciles. All of it runs against the
live cluster, never in CI.

## Zero-trust smoke matrix

`tests/network/zero-trust-smoke.sh` — 12 asserts over ephemeral
`nicolaka/netshoot` pods: global DNS allow, zero-trust default-deny,
S3 contract (namespace + pod-label conjunct, both directions), observability
gate (vmagent-identity probes to vmalert/Longhorn/VMSingle, deny for
unlabeled sources). Run twice (`--cycle 1`, `--cycle 2`) after Flux reports
the touched Kustomizations reconciled; both cycles must be green.

**Known gap — `attach_hubble` fail-open.** On failure the script attaches a
Hubble DROPPED sample, but if the in-cluster `hubble observe` exec fails it
logs a WARNING with a port-forward fallback and continues — the evidence
attachment degrades silently instead of failing loudly. A red matrix with a
missing Hubble sample needs manual follow-up.

## L6 observability rows

Per [testing-and-validation.md](../guides/testing-and-validation.md): L6
targets (zero-target / DOWN diff), liveness (`up{job="X"}`), pipeline
(remote-write queue), rules (alert fired and reached notifier), backup
(snapshot landed and fresh). All **planned**: agreed and specified, none has
produced a real verdict on a real reconcile yet.

## Storage smoke

Longhorn CSI lifecycle probe in `tests/storage/longhorn-smoke-test.yaml`
(Pod + PVC: provision, attach, mount, timestamp I/O loop). Exists; verify
binding (`kubectl get pvc`) and I/O (`kubectl exec ... cat
/mnt/data/test.log`).
