# ADR-134: Vaultwarden Exposure Options

- **Status:** Superseded by ADR-140
- **Date:** 2026-11-21
- **Deciders:** Aner
- **Technical Domain:** Security

## Context

This record compares the exposure postures available for a Vaultwarden human vault on the `athanor` single-node cluster. It was drafted as a docs-only analysis (ODD task `odd/tasks/vaultwarden-integration.md`, T2, S3/S5/S6); the Decision section below was later amended when the operator authorized execution, and it now accepts Option A for this workload. The comparison table and rationale retain the pre-decision trade-offs as evidence. At draft time (2026-11-21) there was **no Vaultwarden instance, service, HTTPRoute, DNS name, certificate, CNP, OIDC client, Authelia rule, SMTP configuration or backup job for Vaultwarden in this worktree**; the accepted workload now lands those objects in `feat/vaultwarden-integration` and is pending merge, so nothing is live yet.

**Reality check (S5).** KeePassXC is a local human vault; OpenBao remains the machine-material SSOT. Vaultwarden's value is sync, sharing and governance of *human* credentials — not stronger encryption, not machine-secret management, and not a replacement for either existing system. A KDBX opened in the KeePassXC GUI is already strongly client-side encrypted, and host agents already materialize machine credentials from OpenBao into one process environment. No machine credential moves to Vaultwarden under any option below. The capability inventory and its gaps are recorded in `docs/audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md`.

**Assumption (S7).** The current environment is single-node, single-human, with no demonstrated second device or sharing need. Multiple devices (sync) or additional humans (collections, user lifecycle) are *conditional triggers*, not established facts. Absent a trigger, "do not deploy" is the honest ROI answer; deploying first and looking for a use afterwards would invent a requirement this record does not make.

### Option comparison

| Option | Functional necessities | Provisioning needed | Trade-offs | Why or when it would be chosen |
|--------|------------------------|---------------------|------------|--------------------------------|
| **A — internal-only + Authelia `ExternalAuth`** | Browser-reachable web vault on an internal `*.athanor.local` hostname; TLS from the existing internal CA; one human login under the existing identity plane; native Vaultwarden auth still configured for break-glass; fail-closed edge enforcement; a real multi-device or sharing trigger must exist before deployment | DNS: one Blocky `customDNS` entry for the new hostname only. TLS/CA: internal wildcard secret in `kube-system` plus trust-manager CA bundle on clients. CNP lanes: gateway Envoy → app port ingress, gateway-Envoy egress to Authelia ext-authz `:9091`, inherited cluster DNS egress; no new DNS block (ADR-037). Gateway: `HTTPRoute` on `internal-gateway` with `PathPrefix /`; a `ReferenceGrant` naming the consumer namespace for the cross-namespace Authelia `backendRef`. OIDC/Authelia: **one** `access_control` rule with `default_policy: deny`, no second policy and no new IdP; edge filter is `ExternalAuth`, not `extensionRef`. SMTP: optional only if invitations or notifications become a real need. RustFS backup: a new `s3://athanor-backups/vaultwarden/` lane with the `s3-client` label and matching CNP only if deployment is authorized | One dependency in front of every protected UI: Authelia down ⇒ `403`, accepted fail-closed; recovery is a route-scoped GitOps revert of the one filter, never a gateway-wide bypass. Bitwarden native API clients cannot complete an interactive redirect, so mobile/desktop CLI paths need a separate decision; this option primarily serves the browser/web UI. No external reachability without tailnet enrollment. Adds route, ACL, grant, CNP, DNS and backup objects to operate | Choose when a networked human vault is justified *and* the homelab's single internal identity plane should enforce it without a second policy. Strongest fit for "one login, one policy, internal-only" if the native-client path is later designed explicitly |
| **B — LAN-only, no identity layer** | App-native authentication only; private network reachability (LAN, or tailnet off-LAN); TLS still required for the browser; no shared login or edge policy; sync works only where the private network reaches | DNS: one internal hostname entry. TLS/CA: same internal wildcard and CA trust as A. CNP lanes: gateway Envoy → app ingress plus inherited DNS egress; no ext-authz egress and no identity-lane work. Gateway: plain internal `HTTPRoute` with no `ExternalAuth` filter and therefore no `ReferenceGrant` for Authelia. OIDC/Authelia: none; no new `access_control` rule. SMTP: optional, same condition as A. RustFS backup: same backup lane requirement as A if the app is deployed | Smallest identity blast radius and no Authelia dependency, but no SSO, no edge-enforced second factor, and no central policy row proving who can reach the UI. Every client handles native credentials; the browser-copy and mobile enrollment stories stay manual. Still a private app: the website-exposure convention forbids a public route or tunnel ingress for it | Choose when one human, native clients and LAN/tailnet access are enough, or when A's redirect-based edge filter would break Bitwarden API clients. This is the minimum-service path if a deployment trigger appears but shared identity enforcement is not wanted |
| **C — public/external with own DNS and TLS** | Internet-reachable own hostname with valid public TLS; strong native 2FA and account/signup controls because no internal session protects the surface; explicit abuse/rate-limit posture and a non-public admin path; off-LAN clients work without tailnet enrollment | DNS: owned `athanor.fyi` or apex entry and its external DNS/tunnel wiring. TLS/CA: public certificate (LE wildcard) terminated at the gateway, Full Strict at the edge, public CA trust for clients; internal CA trust does not cover this name. CNP lanes: external-gateway Envoy → app ingress, required egress lanes, inherited DNS egress. Gateway: `external-gateway` `HTTPRoute` plus LB service; tunnel/DNS-as-code where available. OIDC/Authelia: **not reusable as-is** — the `athanor.local` cookie spans one registrable domain only (ADR-119), so a public login is a separate decision; do not assume an edge filter gives SSO here. SMTP: far more likely to be needed for invitations and password-reset mail. RustFS backup: same backup lane as A/B, with higher restore pressure on an internet-facing service | Largest attack surface: admin panel, API and account enumeration face the internet; CVE and brute-force exposure replace tailnet protection; TLS/DNS renewal and edge configuration become standing work. It contradicts the current "private apps are tailnet-only" convention and requires a threat-sketch amendment to `docs/conventions/website-exposure.md` before any route | Choose only on a demonstrated need for off-LAN access from devices that cannot or will not enroll in the tailnet, with explicit human acceptance of public exposure. Nothing in the recorded triggers asks for this today |
| **D — defer the decision, no deployment yet** | No networked human vault; KeePassXC stays the local human vault and OpenBao the machine-material SSOT. The present browser-copy friction has a cheaper client-only remedy (KeePassXC-Browser); no server is needed to fix it | DNS: none. TLS/CA: none beyond what already exists. CNP lanes: none. Gateway: none. OIDC/Authelia: no new route filter and no new `access_control` rule. SMTP: none. RustFS backup: no Vaultwarden backup object. Only the S6 doctrine debts are recorded here as future prerequisites, not fixed in this slice | Zero new attack surface, zero new service to operate, and zero sync/sharing/governance benefit. The option remains falsifiable: revisit when sync or sharing becomes a real trigger with evidence, not because a report described a capability | Choose while the current single-device, single-human assumption holds. This is the accurate description of the state today and the default until a trigger is established |

### Rationale by option

**A — internal-only plus Authelia `ExternalAuth`.** This is the strongest *design* shape if the decision is ever opened: it reuses ADR-119's one process and one `access_control` block, with `default_policy: deny`, instead of creating a second identity system for one app. The concrete wiring is an internal `HTTPRoute` with an `ExternalAuth` filter, a cross-namespace `ReferenceGrant` so Gateway API accepts the Authelia `backendRef`, and the existing blocked-by-default CNP lanes. Fail-closed `403` on Authelia outage is deliberate; break-glass is reverting the single route filter and reconciling Flux, not weakening the gateway. Before any live route, the `k3d-local-dev` lane must prove the 200/302/401/403 matrix: `200` from the backend with a valid session and `Remote-User` headers, `302` to `https://auth.athanor.local` for an anonymous browser, `401` from a native-auth probe with no credentials (proving app-native auth was not silently replaced), and `403` with Authelia unreachable. The honest cost is that `ExternalAuth` covers browser HTTP, not interactive Bitwarden API clients; that gap must be designed, not assumed away.

**B — LAN-only without an identity layer.** This option removes the Authelia single point of failure and the ext-authz lane entirely, leaving Vaultwarden's own login as the only gate. It is preferable to A when native clients must work without a browser redirect, and it satisfies the "private apps stay private" doctrine as long as reachability remains LAN or tailnet. What it gives up is governance: no shared session, no edge-enforced policy row, and no central proof of who can reach the UI. For a single human with one device, that loss is cheap; for a future sharing scenario it would become the reason to reopen the decision.

**C — public/external with own DNS and TLS.** Public exposure buys reachability, not security. It forces a second registrable-domain identity story because the internal cookie cannot span `athanor.local` and `athanor.fyi`, adds public certificate and LB/tunnel obligations, and puts an authentication surface on the internet. The repository's exposure convention classifies consoles and auth surfaces as private, with no temporary public lane; a public Vaultwarden would need an explicit threat sketch and a convention amendment in the same slice. It is a coherent choice only when off-LAN access without tailnet is a real requirement — absent that, it is cost without a trigger.

**D — defer.** Deferral is not indecision here: with no demonstrated sync or sharing need, the local KeePassXC vault already supplies storage and cryptography and OpenBao already supplies machine material. The audit's one visible friction, manual browser credential transfer, is primarily a missing client extension, not a missing server. Deferring keeps the exposure question open with its triggers written down, and it avoids paying deployment and maintenance cost for capabilities that would sit unused.

## Decision Drivers

- Keep human credentials and machine material in separate systems: KeePassXC local human vault, OpenBao machine-material SSOT, Vaultwarden a possible networked human vault only (S5).
- Do not treat multi-device sync or sharing as an established need (S7); require a trigger before any deployment slice.
- Prefer the existing internal identity plane over a second policy, while accepting its known fail-closed and HTTP-only limits.
- Keep private authentication surfaces off the public internet; no temporary external route.
- Minimize new state: DNS, TLS trust, CNP lanes, gateway objects, SMTP and backup lanes are costs, not prerequisites for a docs-only decision.
- Preserve reversibility: any future change must be a small, independently revertible route or policy edit with a measured test matrix.
- Clear recorded doctrine debts before authoring execution work; do not paper over them in manifests.

## Considered Options

- **A — internal-only + Authelia `ExternalAuth`: ACCEPTED for this workload (see Decision).** It best matches the one-identity-plane doctrine and the internal-only exposure rule. The execution trigger was recorded in the tracker's L8; the Bitwarden native-client path remains a separate decision, and the 200/302/401/403 matrix plus break-glass drill remain owed before any live route.
- **B — LAN-only without identity: viable fallback.** Lower dependency and attack surface, no SSO or centralized policy. Preferable if native-client reachability outranks shared identity enforcement.
- **C — public/external with own DNS and TLS: not recommended on current evidence.** It breaks the private-app exposure rule and duplicates identity across registrable domains; it needs its own convention amendment and human acceptance before any route.
- **D — defer / no deployment: current state.** Correct while the single-human assumption holds; reopen only on recorded evidence of a sync or sharing trigger.
- No option in the comparison table authorizes a workload by itself. The Decision section records the operator's later authorization of Option A, with execution scoped to `odd/tasks/vaultwarden-integration.md`; SMTP and native-client paths remain conditional.

## Decision

1. **Option A is accepted for this workload.** The operator authorized execution of the ODD on 2026-11-21, and exposure is binding: internal-only `*.athanor.local`, tailnet for off-LAN, no public route. Option D described the pre-decision state; Option B stays the documented fallback for native-client-first use; Option C remains unauthorized and needs a separate threat sketch plus convention amendment.
2. **Design shape.** One `ExternalAuth` filter, one `ReferenceGrant`, one existing `access_control` rule with `default_policy: deny`, and route-scoped break-glass by reverting the filter. The fail-closed Authelia dependency and the browser-only nature of the edge filter are accepted with the option, not discovered later.
3. **Current state, stated honestly:** no Vaultwarden is live yet. The execution plan is `Active` on branch `feat/vaultwarden-integration`; manifests, contract entry and routes land in reviewable work units in that branch. No live cluster write happens before the lanes below pass.
4. **Verification owed before any live route:** a `k3d-local-dev` run of the 200/302/401/403 matrix (browser redirect, valid session with forwarded identity headers, native-auth `401`, Authelia-down `403`) plus a break-glass drill that removes the filter and reconciles. The disposable-full k3d slot validated the CNP shape; the 200/302/401/403 matrix and break-glass drill remain pending before any live route.
5. **Scope kept:** this ADR selects exposure only. Chart, image, storage class, namespace, route, secret payload and backup schedule are selected by the ODD execution slices under `odd/tasks/vaultwarden-integration.md`; SMTP stays conditional on an actual invitation need. No secret values appear in this record.

### Prerequisites before any execution slice (S6)

The following doctrine debts are recorded here as explicit prerequisites; neither is fixed in this docs-only slice, and neither may be silently worked around by a later manifest:

1. **House skills are split across two trees.** `internal-app-exposure` and `namespace-contract` exist under `.opencode/skills/` but not under `.agents/skills/`. ADR-113 records that `.opencode/` is not loaded by the harness, so the execution lane would proceed without the internal-exposure and namespace decision procedures. Port both skills to `.agents/skills/` (or an equivalent loaded location) and validate them before authoring routes, CNPs or namespace labels.
2. **The secret contract path is stale in ADR-088.** ADR-088 names `secrets/contract.yaml`, while the machine-readable SSOT is `contracts/contract.yaml` (`docs/conventions/external-secrets-contract.md` and the file in this worktree). Correct the reference through the governed ADR process before any payload contract is authored for a Vaultwarden deployment.

## Consequences

### Positive

- All four exposure postures now have the same comparison axes, so a later choice can be made against evidence instead of rediscovering DNS, TLS, identity and backup work per option.
- The human-versus-machine boundary is explicit: no option proposes moving machine material out of OpenBao or claims stronger encryption than KeePassXC.
- The current "no deployment" state is recorded as a state, not as a hidden assumption; sync and sharing are named triggers for reopening the decision.
- Fail-closed behaviour, route-scoped break-glass and the required test matrix are written down before any route exists, which is where they are cheapest to contest.
- The two S6 doctrine debts are visible as prerequisites, so a later execution slice cannot cite an unloaded skill or a stale contract path as if it were doctrine.

### Negative / Trade-offs

- This ADR does not deliver a running human vault; if a trigger is real, deployment, backup and verification work still has to be authorized separately.
- The leading candidate has a known limitation: edge `ExternalAuth` fits browser HTTP, while Bitwarden native API clients need their own reachable path and policy decision.
- The fail-closed `403` of Option A makes Authelia availability part of vault availability on a single node; the mitigation is a revert drill, not in-band redundancy.
- Option C is compared but left outside current doctrine; a future public requirement needs a threat-sketch amendment and its own acceptance.
- The S6 prerequisites can delay any implementation slice until the skills and ADR reference are corrected; that delay is deliberate.

## Related ADRs

- **ADR-026** — Gateway resources and wildcard TLS certificates live in `kube-system`; the internal hostname reuses that placement.
- **ADR-047** — four-bucket S3 taxonomy; a conditional Vaultwarden backup would use `athanor-backups`, not a new bucket.
- **ADR-050 / ADR-103** — Gateway API exposure through LoadBalancer services; LB-only for external services, relevant only to Option C.
- **ADR-064** — headscale VPN-first access with OIDC deferred; precedent for private reachability without publishing apps.
- **ADR-070** — trust-manager distribution of internal CA trust; used by options A and B, not by the public certificate in C.
- **ADR-088** — secret payload contract; related to the S6 path debt, with `contracts/contract.yaml` as the actual file.
- **ADR-107** — internal-only UI exposure precedent (vmagent) for the plain route shape in Option B.
- **ADR-113** — chart-vehicle default; records that `.opencode/` skills are not loaded, which drives S6 prerequisite 1.
- **ADR-119** — Authelia single identity plane: one `access_control` with `default_policy: deny`, fail-closed `403`, route-scoped break-glass, `ExternalAuth` plus `ReferenceGrant`, and the cookie-domain boundary that separates Option C.
- **ADR-131** — lifecycle classes drive backup membership; a future Vaultwarden state would need a declared class before joining a backup lane.

## References

- `docs/audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md` — capability inventory, S5 reality check and conditional ROI (S7).
- `docs/conventions/ui-authentication.md` — `ExternalAuth` wiring and the 200/302/401/403 verification matrix.
- `docs/conventions/identity-plane-coverage.md` — per-host policy contract; a new gated hostname must be registered there in an execution slice.
- `docs/conventions/website-exposure.md` — absolute public/private split and the new-surface threat-sketch amendment required by Option C.
- `docs/conventions/path-registry.md` and `docs/conventions/rustfs-ops.md` — `s3://athanor-backups/<consumer>/` prefix convention for a conditional backup lane.
- `docs/conventions/external-secrets-contract.md` — identifies `contracts/contract.yaml` as the machine-readable SSOT (S6 debt).
- `.opencode/skills/internal-app-exposure/SKILL.md` and `.opencode/skills/namespace-contract/SKILL.md` — unloaded procedures named in S6; no content is copied here.
- `docs/guides/sso-break-glass.md` — route-filter revert drill referenced by Option A.
- Primary upstream pointers (known URLs; not fetched in this docs-only slice): Vaultwarden source `https://github.com/dani-garcia/vaultwarden` and wiki `https://github.com/dani-garcia/vaultwarden/wiki`; Bitwarden client behaviour `https://bitwarden.com/help/`; Authelia access control `https://www.authelia.com/configuration/security/access-control/`; Gateway API `ReferenceGrant` `https://gateway-api.k8s.io/api-types/referencegrant/` and GEP-1494 `https://gateway-api.k8s.io/geps/gep-1494/`.
