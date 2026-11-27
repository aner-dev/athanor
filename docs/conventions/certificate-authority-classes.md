# Certificate Authority Classes

The homelab runs three certificate authorities with three different trust anchors and
three different failure modes. This document is their SSOT: which class a certificate
belongs to, who validates it, and what rotation breaks.

Two neighbours own adjacent decisions and neither owns this one. [ADR-021](../adr/021-decoupled-global-issuer-and-workload-certificate-strategy.md)
governs **issuer topology only** — it decouples the global `ClusterIssuer` from per-workload
`Certificate` objects and says nothing about which CA signs what. No ADR describes the
OpenBao PKI plane itself; the only written record is the OpenTofu that builds it
(`tofu/openbao/base/pki.tf`). This document closes that gap. Exposure of a
`client-pinned` service is governed separately by
[raw-tcp-vip-exposure](raw-tcp-vip-exposure.md), and the decision that created the first
pinned service is [ADR-153](../adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md).

## 1. The three classes

| Class | Issuer | Who validates the certificate | What rotation breaks | Example in this repo |
| --- | --- | --- | --- | --- |
| **browser-trusted** | Let's Encrypt via cert-manager ACME DNS-01 (`ClusterIssuer` `letsencrypt-cf`, `infrastructure/controllers/core/security/cert-manager/base/security/issuers/cluster-issuer-letsencrypt-cf.yaml:10-30`) | The user's browser or OS trust store — nothing in the cluster | Nothing automated: public roots are renewed by the CA, and `renewBefore` keeps the Secret fresh long before expiry | `athanor-public-wildcard-tls` for `athanor.fyi` + `*.athanor.fyi` (`infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-public.yaml:7-9`), served by `external-gateway` (`infrastructure/controllers/core/networking/cilium/base/networking/gateways/external/gateway-external.yaml:45`) |
| **cluster-internal** | OpenBao PKI: `pki_int` roles `athanor-dot-local`, `cilium-hubble-pki`, `k8s-webhooks` (`tofu/openbao/base/pki.tf:81-98`, `:100-116`, `:118-134`) | Cluster components that already trust the Athanor root: kube-apiserver for admission webhooks, Cilium/Hubble for its own TLS, in-cluster clients of internal names | Renewal math before anything else (see §3); then the intermediate's 2.5-year expiry, which strands every consumer that does not also carry the root | `athanor-internal-wildcard-tls` (`*.athanor.local` via `openbao-pki-issuer` → `pki_int/sign/athanor-dot-local`), External Secrets webhook cert (`openbao-issuer-k8s-webhooks`, `infrastructure/controllers/core/security/external-secrets/base/helm-release.yaml:183-196`), Hubble relay TLS (`openbao-issuer-cilium`, `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:321-329`) |
| **client-pinned** | A dedicated per-service CA, created once by that service's own init ceremony; private key held outside the cluster | The client, by comparing a pinned fingerprint of the CA against the chain it receives — no trust store, no domain name, no public root involved | Losing the CA key = re-onboarding every client. Re-issuing the *server* certificate from the same CA changes nothing the client can see | SimpleX SMP and XFTP relay pair ([ADR-153](../adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md), `odd/tasks/smp-relay-pilot.md`) |

## 2. Cluster-internal: what the OpenBao PKI plane actually is

- Root: `pki_root`, self-signed, `Athanor Homelab Root CA`, 10 years
  (`tofu/openbao/base/pki.tf:5-12,25-34`).
- Intermediate: `pki_int`, `Athanor Homelab Intermediate CA`, ~2.5 years
  (`:14-21,38-55`) — the only signer workloads ever touch.
- Roles cap what a leaked `cert-manager` identity can mint:

  | Role | Consumers | Lifetime | Notes |
  | --- | --- | --- | --- |
  | `athanor-dot-local` | internal names, `athanor.local` + `svc.cluster.local` | `ttl` 24h, `max_ttl` 30d, `no_store` | `allow_subdomains` + `allow_glob_domains` (`tofu/openbao/base/pki.tf:81-98`) |
  | `cilium-hubble-pki` | Cilium/Hubble TLS | `ttl` 24h, `max_ttl` 30d, `no_store` | `allowed_domains = ["cilium.io"]`, `key_type = "any"` (`:100-116`) |
  | `k8s-webhooks` | admission webhook serving certs | `ttl` 24h, `max_ttl` 30d, `no_store` | **`allow_any_name = true`** (`:118-134`, line 125) |

  `cert-manager` reaches them through three `ClusterIssuer` objects that differ only in
  the role path: `openbao-pki-issuer`, `openbao-issuer-cilium`,
  `openbao-issuer-k8s-webhooks`.

This class is the default for anything the cluster validates against itself. It is
**not** the default for anything a human-facing or third-party client validates, and it
is never the answer for a pinned client (§4).

## 3. Rotation, precisely

- **Cluster-internal renewal follows the role cap, not the request.** `max_ttl` caps
  every issued certificate at 30 days, so a `Certificate` asking for longer gets the cap
  and — if `renewBefore` is also at or above the cap — computes a renewal time equal to
  the issuance instant and re-issues forever. That happened:
  the internal wildcard's own manifest records `status.revision` 10065 before
  `duration: 720h` / `renewBefore: 168h` were brought under the cap
  (`infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-internal.yaml:13-20`).
  Any new cluster-internal `Certificate` must be checked against its role's `max_ttl`
  the same way.
- **Consumer-side lookahead must nest inside `duration − renewBefore`.** A
  webhook (or any client) that exits when the serving cert is invalid at
  `now + lookahead` loops forever when `lookahead` exceeds the leaf lifetime
  minus the renew margin: ESO's chart default `lookaheadInterval` (empty =
  2160h) against ≤30d `k8s-webhooks` leaves exited at every 5m check — 673
  silent Completed/0 restarts (`odd/tasks/extra-fallout.md` T2, PR #1018,
  TIL `2026-11-26-eso-webhook-cert-lookahead-loop.md`). Pin the consumer's
  lookahead under the role's effective `duration − renewBefore` (here 168h
  inside the 10d window), never the other way around.
- **The intermediate expires in ~2.5 years.** Consumers trust the root (that is why the
  root is 10 years and the intermediate is not), so rotating the intermediate is a
  re-trust event for anything still pinning only the old chain. Plan it as a ceremony
  with the trust bundle updated first.
- **The pinned CA never rotates on a schedule.** See §5.

## 4. Load-bearing rule: a client-pinned service never uses the shared intermediate

This is a rule, not a preference.

1. **A fingerprint pin is a statement about one key.** The client embeds the CA
   fingerprint, so signing the service with `pki_int` changes the claim the client is
   actually making from *"this exact relay"* to *"anything the Athanor PKI signed"* —
   every leaf the intermediate ever issues satisfies the same pin.
2. **`allow_any_name = true` makes that literal.** The `k8s-webhooks` role
   (`tofu/openbao/base/pki.tf:125`) will sign a certificate for any name at all. Sharing
   that signer with a pinned client means the pin no longer distinguishes the service
   from any other workload holding a `cert-manager` identity, including one that is
   compromised.
3. **It couples one rotation to every pinned client.** The intermediate is a 2.5-year
   object; when it rotates, every pinned client would need re-onboarding at once, for a
   reason that has nothing to do with that client.

So a `client-pinned` service carries its own CA. It is not added to any cluster-wide
trust bundle, and it is never signed by `pki_int`; conversely the shared intermediate
does not gain trust on the pinned client.

## 5. Custody and rotation for the client-pinned class

**Custody.** The per-service CA's private key lives outside the cluster — the OpenBao
host plane, or offline custody where the ceremony requires it. It is never stored in a
Kubernetes Secret, and it is never on the pod volume after the init ceremony: the same
ceremony that creates it must also delete it from that volume, so a running pod cannot
read it and a volume snapshot cannot capture it. The service's log directory is the only
irreplaceable cluster-side state (`odd/tasks/smp-relay-pilot.md`, S7).

**Rotation that is invisible.** Restore the CA key, re-issue the server certificate from
it, restart the pod. The CA fingerprint the clients pinned does not change, so clients
notice nothing. This is the ordinary path and it needs no client interaction.

**Rotation of the CA itself.** A new CA key means a new fingerprint means every client
must re-pin. That is a re-onboarding event per client, not routine maintenance — treat
losing the key as the same event, which is why custody (§5 first paragraph) and the
backup of the CA are the real availability story for a pinned service.

## 6. Choosing a class

- Does an end user's browser or OS validate it? → **browser-trusted**.
- Does only the cluster validate it (API server, webhook, in-cluster client)? →
  **cluster-internal**.
- Does the client validate by fingerprint of a CA the operator controls, and can neither
  a public root nor a private trust store be used? → **client-pinned**, with its own CA.

Anything that fits two classes is a design problem, not a documentation gap: pick the
class of the party that validates, because that is the party rotation breaks.

## 7. Related

- [raw-tcp-vip-exposure](raw-tcp-vip-exposure.md) — how a `client-pinned` service is
  exposed (static VIP, no Gateway, no DNS name).
- [ADR-021](../adr/021-decoupled-global-issuer-and-workload-certificate-strategy.md) —
  issuer topology (decoupled `ClusterIssuer`, per-workload `Certificate`).
- [ADR-070](../adr/070-trust-manager-bundle-distribution-internal-ca-trust.md) — internal
  CA bundle distribution via trust-manager (Proposed): the mechanism for the
  cluster-internal class, out of scope for the pinned one.
- [ADR-153](../adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md) — the first
  `client-pinned` decision.
- `tofu/openbao/base/pki.tf` — the executed definition of the cluster-internal class.
