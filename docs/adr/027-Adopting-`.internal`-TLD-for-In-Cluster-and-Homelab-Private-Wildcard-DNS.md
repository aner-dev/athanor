# ADR 027: Adopting `.internal` TLD for In-Cluster and Homelab Private Wildcard DNS

**Date:** 2026-07-22  
**Status:** Accepted  

## 1. Context and Problem Statement

Our GitOps-driven single-node cluster (**athanor**) leverages an internal Gateway API instance (`internal-gateway`) and local PKI (`mkcert-local-ca`) to route traffic to cluster services securely. 

Originally, internal services were planned under the `*.athanor.local` wildcard zone. However, using `.local` in unicast internal DNS zones conflicts with **RFC 6762**, which reserves `.local` strictly for **Multicast DNS (mDNS)** protocols (e.g., Avahi, Apple Bonjour). Operating unicast DNS under `.local` introduces packet broadcast overhead, resolution delays (5-second timeouts in `systemd-resolved` or `glibc`), and CoreDNS lookup failures within Kubernetes pods. We need to standardize on an RFC-compliant, conflict-free top-level domain (TLD) for all internal ingress routes.

## 2. Decision Drivers

* **RFC Compliance & Protocol Safety:** Avoid mDNS broadcast collisions and lookup delay penalties caused by non-standard `.local` usage.
* **In-Cluster & Local Resolution Stability:** Guarantee predictable, fast unicast DNS resolution across both internal cluster pods and external homelab workstations.
* **Separation of Concerns:** Clear boundary distinction between public routes (`*.athanor.dedyn.io` via deSEC) and private internal routes.
* **Future-Proofing:** Align with modern ICANN and IETF standards for private network namespaces.

## 3. Considered Options

* **Option 1: Retain `.local` Domain (`*.athanor.local`):** Keep existing references, accepting potential mDNS resolution conflicts and system lookup delays.
* **Option 2: Adopt `.home.arpa` (RFC 8375):** Use `*.athanor.home.arpa`, the designated residential home-network domain.
* **Option 3: Adopt Split-Horizon Subdomain (`*.internal.athanor.dedyn.io`):** Use a private subdomain of our public deSEC domain for internal routes.
* **Option 4: Adopt `.internal` TLD (`*.athanor.internal`) (Selected):** Standardize on `*.athanor.internal`, aligning with ICANN's modern private namespace designation.

## 4. Decision Outcome

We will implement **Option 4: Adopt `.internal` TLD (`*.athanor.internal`)**.

By standardizing all internal ingress and local TLS manifests on `athanor.internal` and `*.athanor.internal`, we ensure clean unicast DNS behavior without broadcast collisions or mDNS timeouts.

### Technical Implementation Details

* **Local Wildcard Certificate:** Update the internal `Certificate` manifest in `kube-system` to request `dnsNames: ["athanor.internal", "*.athanor.internal"]`.
* **HTTPRoute Hostnames:** Update all internal application routes (e.g., `rustfs.athanor.internal`) to match the new TLD.
* **Gateway Listener Configuration:** Configure `internal-gateway` to bind listeners to `*.athanor.internal` using the updated TLS secret.

## 5. Consequences

- **Positive:** Eliminates mDNS protocol collisions, broadcast overhead, and resolution delays across cluster nodes and client devices.
- **Positive:** Provides a clean, highly readable architectural boundary between public (`athanor.dedyn.io`) and internal (`athanor.internal`) endpoints.
- **Negative:** Requires updating existing internal `HTTPRoute` hostnames and re-issuing internal TLS certificates under the new SAN specs.
