# A duplicated xDS resource name silently drops an entire CiliumEnvoyConfig

## Context

`https://*.athanor.local` was dead on `internal-gateway`: the CEC
`kube-system/cilium-gateway-internal-gateway` existed in the API, yet the agent had no
listener for it and `cilium-dbg envoy admin config_dump` contained zero references to it.
`Gateway/cilium-internal-gateway` still reported `Programmed=True`, so the Gateway status
looked healthy while the data plane was completely empty.

## Surprise

The agent's CEC reflector parses `spec.resources` and, when the parse fails, discards the
**whole** CEC — no store entry, no Envoy resources, no status on the object:

```
level=warn source=.../pkg/ciliumenvoyconfig/k8s_reflector.go:136
msg="Skipping CiliumEnvoyConfig due to malformed xDS resources"
error="duplicate Cluster name \"<ns>/<cec>/forgejo:forgejo-forgejo-http:3000\""
```

The live CEC carried the Cluster `forgejo:forgejo-forgejo-http:3000` twice (byte-identical),
because two listeners of the same Gateway served the same backend:
`websecure` (443, TLS terminate) and `forgejo-tls` (9443, TLS passthrough). The operator
emits the Cluster once per listener. A single duplicated name cost the Gateway **every**
listener, not just the duplicated cluster.

Three things made this hard to see:

- `Gateway Programmed=True` is the operator's own status and is not evidence that the agent
  ingested the CEC.
- `cilium-dbg statedb` `health` showed `job-reconcile :: OK, N object(s)`, so the drop is
  below the health surface.
- The warning names the object, but at `warn` level it is easy to miss and it is not the
  object's own status.

## What to do next time

- When a Gateway has no data-plane presence but reports `Programmed=True`, check the agent's
  CEC reflector directly: `cilium-dbg statedb` (`ciliumenvoyconfigs`, `envoy-resources`) and
  `cilium-dbg envoy admin {listeners,config_dump}`.
- Suspect duplicate xDS resource names whenever the same backend Service is referenced from
  more than one listener of one Gateway. Verify with
  `jq '[.spec.resources[]|select(."@type"|test("Cluster"))|.name]|group_by(.)[]|select(length>1)'`.
- Reproduce safely in a scratch namespace: a byte-faithful copy of the CEC reproduces the
  drop, and the same copy with the duplicate removed ingests and materialises listeners —
  no productive object needs to be touched.
- Prefer giving a second listener its own backend Service (or its own Gateway) over sharing
  one backend across listeners until this is resolved upstream.
