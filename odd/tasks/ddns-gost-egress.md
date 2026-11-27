# ddns-gost-egress — namespace-local forward proxy for ddns-updater

Status: Active
Lane: `feat/ddns-gost-egress` off `forgejo/main` (fc6f7e0e1)
Validation lane: disposable-full (CNP in diff; k3d-local-dev table)

## Specs

- S1: lane order — "si, abrilo y ejecutalo de punta a punta".
- S2: design — namespace-local `ddns-gost` replica, mold copied from
  `apps/miniflux/base/helm-release-gost.yaml` + `networking/cnp-gost.yaml`
  (same image pin `gogost/gost:3.3.3`, HTTP `:8888` only, app-ANDed ingress
  peer, `NO_PROXY` for cluster ranges). Do NOT point ddns at `media/gost`
  (media-only verdict; widening needs a security ADR per
  `docs/research/gost-egress-scope-decision.md`).
- S3: acceptance — ddns-updater CronJob `Completed` with a real propagated
  IP, zero new `toFQDNs` lanes added (the old `toFQDNs` lane is removed).

## Tasks

- T1 (doc+lane): this document as commit #1; Engram mirror; todo. Route: lane plumbing.
- T2 (proxy): `apps/ddns-updater/base/helm-release-gost.yaml` +
  `base/networking/cnp-gost.yaml` + base kustomization wiring.
- T3 (consumer): CronJob `HTTP(S)_PROXY` + `NO_PROXY` env; replace the
  `toFQDNs` egress lane with a `toEndpoints ddns-gost:8888` lane (keep DNS).
- T4 (contract): `tests/gost-ddns-contract.sh` asserting mold parity +
  house validators green. Route: tests with code.
- T5 (k3d): validation ceiling recorded 2026-11-25 — full disposable+Flux
  bootstrap NOT run (blocked: SOPS age key needs a secret ceremony outside
  this scope; disproportionate for a mold-copy with 3 prod precedents).
  Achieved instead: `helm template` against pinned chart 5.3.0 (exit 0,
  Deployment+Service+ServiceAccount, image string = exact pin) +
  kubeconform -strict on rendered (3/3) + `kubectl apply --dry-run=server`
  against the live API incl. Cilium CRD schemas (5/5: 2 CNPs, Deploy, Svc,
  SA). True live gate = post-merge Flux reconcile + CronJob Completed.
- T6 (land): PR to forgejo, post-merge gate = next CronJob run `Completed`
  with `changed=` log line, then retire lane.

## Log

- L1 (2026-11-25, operator verbatim): "si, abrilo y ejecutalo de punta a punta".
  Context: parked-doc PR #970 merged; gost proven to exist (3 live instances,
  media-only doctrine); ddns-updater has no proxy env and keeps failing on
  `toFQDNs` (Errno 113). Decision: namespace-local replica, not media reuse.
