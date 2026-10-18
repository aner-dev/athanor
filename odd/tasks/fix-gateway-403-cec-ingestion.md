# CEC ingestion — evidence bundle and upstream issue draft

> **HISTORICAL SNAPSHOT — captured 2026-10-17 BEFORE the fix landed.** Read the rows below as
> the record that motivated the fix, not as current state. In particular, the topology tables
> describe the listener and route shape of that moment (`TLS` + `mode: Passthrough`
> `forgejo-tls` listener with two `TLSRoute`s); F3 (`f31f3e44`) replaced that with
> `protocol: TCP` + one `TCPRoute`, and the duplicate-Cluster trigger is therefore
> structurally gone. The §7 upstream draft is still UNPUBLISHED — user decides, do not post.
> Current state: `odd/tasks/fix-gateway-403.md`.

Companion to `odd/tasks/fix-gateway-403.md`. Investigation authorized 2026-10-17
(read-only cluster + reversible scratch CEC / log-level experiments). All evidence
below was captured live on that date; raw captures are referenced by command.

## 1. Symptom (restated, live)

- `CiliumEnvoyConfig kube-system/cilium-gateway-internal-gateway` exists in the API
  (created `2026-10-17T14:28:49Z`, uid `39bbeed0-867a-4c32-b67a-80b5a5c4e0a4`).
- The Cilium agent never ingests it: not in `statedb.ciliumenvoyconfigs`, no
  `envoy-resources` entry, and **zero** presence in Envoy listeners / xDS.
- `Gateway/cilium-internal-gateway` still reports `Programmed=True` — the operator's
  own status, independent of agent ingestion. **Not a usable signal.**
- The sibling `kube-system/cilium-gateway-external-gateway` CEC is ingested normally
  (`envoy-resources` present, Envoy listener
  `kube-system/cilium-gateway-external-gateway/listener::127.0.0.1:10049`).

## 2. Discriminating experiment 1 — is it this CEC or the whole pipeline?

A minimal scratch CEC (`cec-probe/cec-probe`, own namespace + Service) was created
(fully reversible). Result: **ingested within 20 s**.

```
# before
job-k8s-reflector-ciliumenvoyconfigs-cec :: 1 upserted, 0 deleted, 1 total objects
# after creating cec-probe/cec-probe
job-k8s-reflector-ciliumenvoyconfigs-cec :: 1 upserted, 0 deleted, 2 total objects
stateDB ciliumenvoyconfigs: cec-probe/cec-probe, kube-system/cilium-gateway-external-gateway
```

→ The LIST/WATCH pipeline works and delivers new CECs. The failure is object-specific.

## 3. Discriminating experiment 2 — content vs identity

A **byte-faithful copy** of the real object was created
(`cec-probe/cec-internal-copy`: exact `spec.resources` of the live internal CEC,
`spec.services` remapped to a scratch Service). Result: **silently dropped**, and the
agent finally named the mechanism:

```
level=warn source=/go/src/github.com/cilium/cilium/pkg/ciliumenvoyconfig/k8s_reflector.go:136
msg="Skipping CiliumEnvoyConfig due to malformed xDS resources"
module=agent.controlplane.ciliumenvoyconfig
k8sNamespace=cec-probe name=cec-internal-copy
error="duplicate Cluster name \"cec-probe/cec-internal-copy/forgejo:forgejo-forgejo-http:3000\""
```

→ The reflector parses `spec.resources`; on a parse error the **entire CEC is skipped**
(warn only, never upserted to the store, no status on the object).

## 4. Root cause (proven)

The live internal CEC contains the Cluster `forgejo:forgejo-forgejo-http:3000` **twice**
(two byte-identical resources, sha256 prefix `7136de2d417a8b51`):

```
$ kubectl -n kube-system get cec cilium-gateway-internal-gateway -o json \
  | jq -r '[.spec.resources[]|select(."@type"|test("Cluster"))|.name]|group_by(.)[]|select(length>1)|"DUPLICATE x\(length): \(.[0])"'
DUPLICATE x2: forgejo:forgejo-forgejo-http:3000
```

`spec.resources` histogram: 2 Listener + 2 RouteConfiguration + 10 Cluster
(9 unique — `forgejo:forgejo-forgejo-http:3000` duplicated).

`pkg/ciliumenvoyconfig/k8s_reflector.go` treats duplicate xDS resource names as
"malformed xDS resources" and drops the whole object. Because `internal-gateway` is a
single CEC, this removes **all** its listeners/routes, not just the duplicated one.

## 5. Discriminating experiment 3 — dedupe closes the circuit

`cec-probe/cec-internal-copy-dedup`: identical to experiment 2 **minus the second
`forgejo:forgejo-forgejo-http:3000` cluster**. Result: **ingested, and it materialises
real Envoy listeners**:

```
# envoy admin listeners (excerpt)
cec-probe/cec-internal-copy-dedup/listener::127.0.0.1:10613
cec-probe/cec-internal-copy-dedup/listener-443::127.0.0.1:14000
# no "Skipping CiliumEnvoyConfig" warning
# statedb: cec-probe/cec-internal-copy-dedup present; envoy-resources: cec cec-probe/cec-internal-copy-dedup
```

Meanwhile the real object still has **zero** xDS presence:

```
$ cilium-dbg envoy admin config_dump | rg -o 'cilium-gateway-internal-gateway[^"]*'
(none)
```

→ Removing the duplicate resource name is sufficient to make the CEC ingest and serve.

## 6. Trigger of the duplicate (evidence-based inference)

Live route set of `Gateway/kube-system/internal-gateway` (operator log:
`numRoutes=10` HTTPRoute, `numRoutes=2` TLSRoute, `numRoutes=2` TCPRoute):

| Route | Listener (port / TLS mode) | Backend |
|---|---|---|
| `HTTPRoute forgejo-http` | `websecure` 443 terminate | `forgejo-forgejo-http:3000` |
| `HTTPRoute forgejo-container-registry-http` | `websecure` 443 terminate | `forgejo-forgejo-http:3000` |
| `TLSRoute forgejo-tls-ui` | `forgejo-tls` 9443 passthrough | `forgejo-forgejo-http:3000` |
| `TLSRoute forgejo-tls-registry` | `forgejo-tls` 9443 passthrough | `forgejo-forgejo-http:3000` |

The same backend Service is referenced from **two different listeners** (HTTPS-terminate
`websecure` and TLS-passthrough `forgejo-tls`) and the operator emits the same Cluster
name once per listener, producing the duplicate. `forgejo-tls` is the F2 workaround
listener (commit `a53d0e6`, 2026-10-16); the CEC was regenerated at
`2026-10-17T14:28:49Z`. The sibling `external-gateway` has one listener and no
duplicate.

Status: **inference, not yet reproduced in isolation** — reproducing the operator side
requires a scratch Gateway (2 listeners sharing one backend). The agent-side mechanism
(sections 3–5) is proven and sufficient to explain the failure; the trigger attribution
is what the upstream issue should ask upstream to confirm.

## 7. Upstream issue draft (DO NOT PUBLISH — user decides)

Repository: `cilium/cilium`. Suggested labels: `kind/bug`, `sig/gateway-api`,
`area/envoy`.

**Title:** A CiliumEnvoyConfig with a duplicated xDS resource name is silently dropped by
the agent, and a Gateway with two listeners sharing one backend produces such a CEC

**Body:**

### What happened

A `CiliumEnvoyConfig` whose `spec.resources` contains two entries with the same type and
name (a duplicated `Cluster`) is discarded in full by the Cilium agent:

```
level=warn source=/go/src/github.com/cilium/cilium/pkg/ciliumenvoyconfig/k8s_reflector.go:136
msg="Skipping CiliumEnvoyConfig due to malformed xDS resources"
error="duplicate Cluster name \"<ns>/<cec>/<svc>:<port>\""
```

The object never reaches the store, no Envoy resources are produced, and the
`Gateway` keeps reporting `Programmed=True` (the operator writes that status
independently of agent ingestion). The result is a silently dead Gateway: no Envoy
listener, no xDS resources, no object status. Because a Gateway is a single CEC, one
duplicated resource name removes every listener of that Gateway.

### How the duplicate arises (needs upstream confirmation)

When two listeners of the same Gateway route to the same backend Service — here an
HTTPS-terminate listener (`websecure`) and a TLS-passthrough listener (`forgejo-tls`),
both routing `forgejo-forgejo-http:3000` — the operator-generated CEC contains the
Cluster resource twice with the identical name.

### Reproduction

Cluster: single-node k3s v1.34.5+k3s1, kube image `quay.io/cilium/cilium:v1.20.3`,
operator `quay.io/cilium/operator-generic:v1.20.3`, Envoy
`quay.io/cilium/cilium-envoy:v1.38.6`.

1. Take any working CEC and duplicate one of its `Cluster` entries under the same
   `name` (no Gateway needed):
   ```
   kubectl get cec <ns>/<cec> -o json \
     | jq '.spec.resources += [.spec.resources[]|select(."@type"|test("Cluster"))][0:1]' ... 
   ```
   (our exact object is `kube-system/cilium-gateway-internal-gateway`, which already
   carries the duplicate)
2. Observe the agent warning above and the absence of the CEC/managed resources:
   - `cilium-dbg statedb` → `ciliumenvoyconfigs` does not list it,
   - `cilium-dbg envoy admin listeners` → no listener,
   - `cilium-dbg envoy admin config_dump` → object name absent.

Deleting only the duplicated `Cluster` from the CEC makes it ingest and produce
listeners (verified live with a scratch copy).

### Expected

- De-duplicate identical xDS resources, or skip only the offending resource; and
- surface the failure on the object (status/event) so a dropped CEC is observable, since
  `Gateway Programmed=True` masks it.

### Additional

`cilium-dbg statedb` `health` reports `job-reconcile :: OK, N object(s)` while the
reflector reports `1 total objects` for the same resource, i.e. the drop is entirely
below the health surface.

## 8. Raw captures (local, not committed)

`/tmp/opencode/cec-inv/` holds: `external.yaml`, `internal.yaml`, `internal-copy.yaml`,
`internal-copy-dedup.yaml`, `probe.yaml`, `statedb{,-before,-after,-copy,-dedup}.json`.
