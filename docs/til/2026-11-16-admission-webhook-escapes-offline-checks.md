# A CRD validated by an admission webhook escapes every offline check

**Date**: 2026-11-16
**Context**: wiring the `auth-vip-probe` (a `VMProbe` for VictoriaMetrics) to prove the in-cluster
issuer bridge works. Every offline gate went green and the merge broke `layer-03`.

## What happened

The probe needed a blackbox-exporter target with several non-default options (VIP address, explicit
`Host` header, SNI, `insecure_skip_verify`). Written the obvious way, that block was a `static` key:

```yaml
staticConfig:
  static:
    - targets: [https://192.168.100.241/]
      labels: { module: auth_vip_tls_host }
```

`kustomize build` passed. `validate-kubeconform` passed. `check-base-integrity` passed. Every offline
check in the repository passed, because a `CustomResourceDefinition` is just a schema — and none of
those tools talks to a cluster that knows which fields the operator actually accepts.

The operator's **admission webhook** rejected it after merge:

```
json: unknown field "static"
```

The field is `staticConfig.targets`. One word.

## Why this class of error is invisible offline

- `kustomize build` merges text. It does not validate against a CRD's OpenAPI schema.
- `kubeconform` validates *known* schemas; with `-ignore-missing-schemas` (the usual setting for CRDs)
  an unknown CRD is a green skip, not a failure.
- The CRD's own `openAPIV3Schema` was not what rejected the object: the **webhook** was, and a webhook
  is server-side logic running against the live cluster.

So the offline suite was not wrong — it was answering a different question.

## The one command that catches it

```bash
kubectl apply --dry-run=server -f <rendered-manifests>
```

`--dry-run=server` sends the object through the API server's defaulting, validation **and** the
mutating/validating webhooks, then discards it. It is the only offline-adjacent check that asks the
cluster that will receive the object.

## The rule

For any change to a CRD-backed resource whose schema is enforced by an operator webhook, the offline
suite is necessary and **not sufficient**: add one `--dry-run=server` of the rendered manifest before
merging. It costs seconds and it is the only check that sees the fields the operator refuses.

Corollary: when a green offline suite is followed by a break, look for a **server-side validator** —
webhook, defaulting, or a controller that rewrites the object — before doubting the manifests
themselves.
