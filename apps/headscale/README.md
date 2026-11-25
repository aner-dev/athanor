# Headscale

Self-hosted Tailscale control plane for the homelab WireGuard mesh. Single replica on SQLite with an embedded DERP relay, MagicDNS for node-to-node hostnames, and automatic API key rotation. Flux reconciles `base/` through `production/` with Kustomize as the sole label injector.

## Layout

| Path | Contents |
|------|----------|
| `base/headscale-server.yaml` | `Headscale` CR: version, storage, `server_url`, listeners, database, DERP, DNS, API key rotation |
| `base/headscale-user.yaml` | Default Headscale user |
| `base/namespace.yaml` | `headscale-system` namespace |
| `base/kustomization.yaml` | Namespace pin + resources + `labels:` transformer (SSOT) |
| `production/kustomization.yaml` | Overlays `../base` (no divergence today) |

## `headscale-server.yaml` rationale

| Block | Decision |
|-------|----------|
| `version: v0.29.4`, `replicas: 1` | Pinned single instance; fits the single-node cluster, no HA to operate |
| `persistent_volume_claim` (5Gi, `longhorn-strict-local`, Retain) | SQLite state survives pod rescheduling; deterministic size and class per ADR-079 |
| `server_url: https://vpn.athanor.fyi` | Public flip (T1 headscale-access, 2026-10-28): external-gateway + LE wildcard + CF tunnel. Android trusts public roots only (user CAs ignored — tailscale#8085); the `.local` name stays on the internal route (dual routes, one backend). Zero nodes enrolled: free change. |
| `listen_addr: 0.0.0.0:8080`, `grpc_listen_addr: 0.0.0.0:50443` + `grpc_allow_insecure: true` | Plaintext inside the cluster; Cilium Gateway owns the edge TLS boundary |
| `database.type: sqlite` | SQLite over PostgreSQL per ADR-079; WAL-safe file backup, no CNPG Cluster |
| `derp.server` (region 999 `athanor-relay`, STUN `:3478`) | Embedded relay configured but unexposed (deferred — see DERP section below) |
| `dns` (`magic_dns: true`, `base_domain: ts.athanor.fyi`) | Hostname-based node-to-node traffic instead of raw Tailscale IPs. `dedyn` placeholder retired (never registered — verified NXDOMAIN); free change with zero nodes. |
| `api_key.auto_manage` (operator API key: 90d expiry, 10d rotation buffer) | Admin API key rotates before it lapses; no manual reissue. Not for node enrollment — see pre-auth key standard below |

## Why `headscale-server.yaml` carries no `metadata.labels`

Deliberate omission, not an oversight. Governance labels flow exclusively from the `labels:` transformer in `base/kustomization.yaml`:

```yaml
labels:
  - includeSelectors: false
    pairs:
      app.kubernetes.io/name: headscale
      app.kubernetes.io/part-of: headscale
      athanor.io/delivery-method: gitops
```

- **Single source of truth.** Kustomize injects these tags into every rendered manifest (including this CR) at Flux reconcile time. Declaring the same keys on the resource would duplicate the source of truth.
- **Collision avoidance.** Defining identical keys in both the resource and the transformer produces `yaml: unmarshal errors: mapping key already defined` and fails reconciliation (ADR-045).
- **Selector safety.** The transformer uses `includeSelectors: false`, so immutable selectors are never rewritten (ADR-045, consolidated by ADR-058).
- **Exception that proves the rule.** Only narrow functional labels consumed by Cilium policies (e.g. `athanor.io/network-zone`) belong hardcoded in manifests or pod templates — never governance tags.

Edit labels in `base/kustomization.yaml`. Leave this file to runtime workload parameters.

## Why `baseline`, not `restricted`, for Pod Security

`headscale-system` enforces the `baseline` Pod Security Standard (`namespace.yaml`). Deliberate, not lax.

| Question | Answer |
|----------|--------|
| What would `restricted` demand? | Every pod must declare `runAsNonRoot: true`, `seccompProfile.type: RuntimeDefault`, `allowPrivilegeEscalation: false`, and `capabilities.drop: ["ALL"]` — otherwise the API server rejects it at admission. |
| Why can't we satisfy that? | We don't author these pods. The server StatefulSet is rendered by the upstream `headscale-operator` chart (0.4.0, installed with empty values) from the `Headscale` CR. Our manifests set zero `securityContext` fields anywhere on this path, and the chart/CR exposes no knobs for them — so `enforce: restricted` would reject the operator-generated pods and the workload would never start. |
| What does `baseline` still give us? | It bans the genuinely dangerous surface: host namespaces, `privileged`, hostPath escapes, and friends. What it permits is ordinary operator-default pods. |
| Is this consistent with the rest of the cluster? | Yes — it's the house pattern: hand-authored Deployments (`blocky`, `linkding`, `forgejo`, `ntfy`) carry `restricted` because we write their pod specs; third-party controllers (`headscale-operator`, `cert-manager`, `external-secrets`, `openbao`) sit at `baseline`; host-access daemons (`cilium`, `longhorn`, `node-exporter`) need `privileged`. |
| Upgrade path? | When the upstream chart/CR gains `podSecurityContext`/`securityContext` support (or the image ships non-root + seccomp-safe defaults), set them and flip the namespace label to `restricted`. Patching operator-rendered pods via Kustomize post-render is possible but fragile across upgrades — not worth it for a single control-plane pod. |

## MagicDNS vs. Blocky: why Blocky does not replace it

Three DNS planes, three owners. Blocky never substitutes MagicDNS — at most it complements it later.

| Plane | Owner | Scope |
|-------|-------|-------|
| Overlay (`*.ts.athanor.fyi` → `100.x`) | MagicDNS (this stack) | Only nodes enrolled in the tailnet |
| LAN (`*.athanor.local` → `192.168.100.241`) | Blocky (`customDNS` in `infrastructure/.../blocky/base/config.yaml:82-89`) | LAN + cluster via `192.168.100.242:53` |
| Public (`vpn.athanor.fyi`) | Cloudflare (proxied CNAME → tunnel → external-gateway) | Internet |

Verified in-repo: Blocky answers DNS on LAN through a LoadBalancer (`helm-release.yaml`, `.242:53` UDP/TCP) with Quad9 encrypted upstreams, denylist blocking, and a hand-authored Deployment that meets `restricted` (`runAsNonRoot`, `RuntimeDefault` seccomp, `drop: ["ALL"]` + `NET_BIND_SERVICE`). It holds zero tailnet knowledge — no `100.x`, no `base_domain`, no headscale reference anywhere under `blocky/` or `blocky-ui/`.

Why replacement is impossible, not just inadvisable:

- **Only the control plane knows the overlay.** `100.x` addresses exist solely inside WireGuard. Blocky cannot be authoritative for a zone whose data it can never observe; hand-copying tailnet A records into `customDNS` would rot into split-brain.
- **Reachability points the wrong way.** Remote tailnet clients (the whole point of the mesh) cannot reach LAN-only `.242`. Disabling MagicDNS in favor of Blocky would blind exactly the clients the tailnet exists for.
- **Different jobs.** MagicDNS is an automatic per-node phonebook (one FQDN per machine, control-plane distributed, answered locally per node). Blocky is a filtering resolver (blocklists, `clientLookup` per-pod lanes, conditional forwarding — see `docs/guides/blocky-deployment.md`). Neither implements the other.

Legitimate future combination (explicitly out of scope today — see `odd/tasks/headscale-deployment.md` follow-up "MagicDNS-vs-Blocky full reconciliation"):

1. Headscale announces Blocky as a tailnet nameserver (global or split-DNS for `athanor.local`), so roaming clients resolve LAN names and keep ad-blocking on the road. Prerequisites: real `base_domain` (placeholders still present), operator CRD support for `dns.nameservers` (verify against pinned chart 0.4.0; bump is a separate follow-up), and tailnet→LAN reachability via a subnet router advertising `192.168.100.0/24`. Without the router, announcing Blocky is useless.
2. Headscale `dns.extra_records` for a handful of static tailnet names. Minor; only if a real need appears.

Until then: MagicDNS names the overlay, Blocky filters the LAN, the CF tunnel serves the internet.

Split-horizon for the public name (T1): Blocky `customDNS` maps `vpn.athanor.fyi`
to the external-gateway VIP (`.240` live) so LAN clients skip the CF round-trip;
off-LAN resolves via CF to the tunnel. Manifest line:
`infrastructure/.../blocky/base/config.yaml` (`vpn.athanor.fyi: 192.168.100.240`).

## Follow-up: tailnet nameserver announcement (gated, not started)

The future integration is planned in `odd/tasks/blocky-headscale-integration.md` (DRAFT — execution not authorized). Do not start it until ALL four gates clear, in order: G1 paid VPS with publicly reachable `server_url`; G2 public zone landed (`athanor.fyi` via Cloudflare — the deSEC track is superseded, see the banner below); G3 remote tailnet login proven from outside; G4 operator CRD confirmed to support `dns.nameservers`. H1 (chart DNS surface) and H2 (subnet router, LAN-validable) are VPS-independent and may advance early; H3 (announcing Blocky as split-DNS) waits for all gates.

## DERP relay: configured but unexposed (deferred)

WireGuard always prefers a direct P2P UDP path. STUN (`udp/3478`) helps peers discover their public address for hole punching; when both sides sit behind hard NAT/firewalls, direct fails and traffic falls back to a DERP relay (Designated Encrypted Relay for Packets), which forwards already-encrypted packets without ever being able to read them. DERP is the last resort after direct and peer relays.

Current state (verified, not assumed):

- `base/headscale-server.yaml:39-48` sets `derp.server.enabled: true` (region 999 `athanor-relay`, `stun_listen_addr: 0.0.0.0:3478`, `private_key_path` on the data volume). The process runs and the key persists — no boot error.
- The relay is unreachable from outside: `base/service.yaml:15-20` exposes only `:8080` TCP (ClusterIP), `base/networking/route-http.yaml` routes only internal `vpn.athanor.local → :8080`, and `base/networking/cnp.yaml:11-41` admits ingress only to `:8080` TCP plus operator gRPC `:50443`. Gateways serve 80/443 only. No UDP `:3478` route, no `:41641` WireGuard exposure, no LB allocation. The CR also sets no public `ipv4`/`ipv6`, which upstream recommends for relay stability.

Decision (agreed 2026-10-13, re-confirmed T1 2026-10-28): keep `enabled: true`, expose nothing. Public Tailscale relays stay the fallback (zero infra, encrypted anyway); the embedded `athanor-relay` stays configured-but-unexposed. This matches ADR-064 §4 (control-plane-first, relay later) and is correct for LAN-first use, where peers connect directly. Rationale: on a single node, an exposed relay turns the box into the bottleneck for all relayed traffic while buying zero availability; upstream treats custom DERP as rarely needed and prefers peer relays when relaying is frequent.

Reopen when the need knocks: remote login proven from outside (G3) AND `tailscale status` / `netcheck` showing peers falling back to relay (ideally to third-party DERPs). Then the mechanics are: set public `ipv4`/`ipv6` in `derp.server`, expose `udp/3478` + DERP over HTTPS `:443` with a valid certificate (`server_url` is already https, which DERP requires), add the Service ports, open the CNP UDP lane, allocate an LB address, and decide the DERP map (drop Tailscale public regions for full sovereignty vs keep them as fallback). Cost to budget: one LB address, one UDP policy lane, and relay bandwidth on the single node.

## OIDC: deferred, pre-auth keys stand (agreed 2026-10-13)

No OIDC in this workload. Authority: ADR-064 §3 (access first, SSO when an issuer exists). Zero IdP manifests exist in repo — only a commented Authelia stub in Forgejo and an OpenBao JWT role awaiting humans that do not exist yet.

Why defer: a single user (`anerleon`) owns every node, enrollment works via pre-auth keys, and there is no guest/family isolation need. OIDC alone would not even buy segmentation: upstream OIDC groups only filter who may enroll, they cannot drive policy rules — real isolation additionally requires `policy.mode=database` + ACLs. The identity-plane cost (Authentik: server + worker + PostgreSQL; Kanidm: lighter, own database) is unjustified for one identity; an IdP amortizes when shared across apps (Forgejo, Grafana, OpenBao humans), not when headscale alone pays it.

Lean when landing: Kanidm (no PostgreSQL, lighter footprint) unless SAML/LDAP/proxy breadth is required — then Authentik.

Reopen triggers: a second human identity, device-turnover pain, enforced expiry/re-auth need, or SSO demand converging across 2+ apps.

Landing mechanics: public issuer URL, `client_id` + `client_secret` via ESO, PKCE `S256`, `allowed_domains`/`allowed_groups` filters, email-claim → `HeadscaleUser` mapping (set the real claim-matching address then; dummy today), node expiry policy, and Headplane `world:443` egress to the issuer. Migration risk: the existing user carries no `provider_identifier` — expect duplicate/orphaned-user handling or node re-enrollment; headscale supports a single provider, so switching IdPs later needs `users`-table surgery.

## Node enrollment: pre-auth key standard

Two key types — do not confuse them:

| | Operator API key | Pre-auth key |
|---|---|---|
| Purpose | Admin API access (operator, Headplane, CLI) | Node enrollment (`tailscale up --auth-key`) |
| Lifecycle | Sidecar auto-manages: creates + rotates (90d expiry, 10d buffer), Secret `headscale-sample-api-key`. No ESO — ESO would fight rotation. | Imperative, per need: console (**Access → Auth keys**) or `headscale preauthkeys create --user <ID>`. Stored in headscale's SQLite, never in git. |
| Scope | Never for nodes | Never for API access |

Upstream defaults: single-use, valid 1 hour. Flags: `--reusable` (multi-device), `--expiration <dur>` (e.g. `24h`), `--ephemeral` (node self-removes on offline — transient/CI nodes), `--tags tag:<name>` (tagged/service nodes).

Standard for this tailnet:

- Personal devices: defaults (single-use, ≤1h expiry). A leaked key enrolls at most one node inside the hour.
- Tagged/automation fleets: `--reusable` + `--tags` + short `--expiration`; rotate by expiring (`headscale preauthkeys expire`) and issuing fresh.
- Transient nodes (CI/containers): add `--ephemeral` so they self-clean without manual deletion.
- Never commit keys to git. Keys are bearer tokens — whoever holds one joins the tailnet.
- Audit/revoke: `headscale preauthkeys list --user <name>` (ID, reusable, ephemeral, used, expiration); revoke via expire/delete; force node re-auth with `headscale nodes expire`.
- Keys never flow through ESO/OpenBao: ESO syncs external-store → cluster, but key values are generated *inside* headscale — the direction is reversed. (ESO enters the picture with OIDC's `client_secret`, never with enrollment keys.)

Future: `HeadscalePreAuthKey` CR migration (deferred in all tracks — enrollment works via the current path). Suitability rule (agreed 2026-10-13): personal devices stay imperative (single-use, ≤1h); the CR is reserved for tagged/automation fleets needing key lifecycle (rotation, short expiry, ephemeral). Rationale: the CR keeps metadata in git with the value server-generated into a `Secret`, but empty `expiration` means a never-expiring key, and consume-once keys reconcile poorly — declarative long-lived bearer tokens are strictly worse than ephemeral imperative ones. Revisit when a tagged service fleet or CI ephemeral nodes exist.

## Subnet router + exit node posture (agreed 2026-10-13)

- **Subnet router: yes, `192.168.100.0/24`, on the k3s host.** The cluster node is always home, so it carries the tailnet→LAN path (planned H2 in `odd/tasks/blocky-headscale-integration.md`; execution not started). Mechanics when landing: `tailscale up --advertise-routes=192.168.100.0/24` (SNAT default on, OS IP forwarding on), approve the route in Headplane/CLI, clients accept routes. Without the router, street clients join the tailnet but cannot reach LAN services (Navidrome, Jellyfin) — enrollment is not access.
- **Exit node: no.** Routing all client traffic (`0.0.0.0/0`) through the asymmetric home uplink buys nothing for the stated need (LAN services are reached via subnet routes, not via exit). Revisit for road ad-blocking (paired with Blocky split-DNS H3) or untrusted-WiFi privacy. Mechanics are identical to subnet routes when that day comes.

## Secrets posture: no ExternalSecrets today (agreed 2026-10-13)

This workload ships zero `ExternalSecret` objects, deliberately — not an omission:

| Secret | Vehicle today | Why not ESO |
|---|---|---|
| Operator API key (`headscale-sample-api-key`) | apikey-manager sidecar owns end-to-end (creates without ownerReference, rotates 90d/10d, operator deletes on teardown) | ESO ownership on the SAME secret would fight rotation |
| Pre-auth keys | Generated inside headscale, live in its SQLite, consumed on use | ESO syncs external-store → cluster; key values flow the opposite direction |
| TLS wildcard | Gateway-served `athanor-internal-wildcard-tls` (OpenBao issuer, cert-manager managed) | Not a workload secret at all |

The single future exception: OIDC `client_secret` arrives via ESO + OpenBao the day an issuer lands (classic direction, classic vehicle). Until then, adding an ExternalSecret here would be either a fight (api-key) or a no-op (pre-auth). This refines ADR-064 §5 ("everything via ESO") for operator-owned rotation realities.

## Tailscale PAM / SSH: not for this homelab (agreed 2026-10-14)

PAM here means identity-aware SSH without static keys (node-key auth, policy-driven `ssh:` rules, check-mode re-auth, session recording for audit). Verdict: NO. Single full-trust human, no auditors, no compliance, no second identity — there is no consumer for check mode (needs an IdP, absent) or recording (needs log infra, absent). LAN SSH with keys already works. Cheapest future step if keyless own-device SSH is ever wanted: basic Tailscale SSH (`tailscale set --ssh` + `accept` rule once `policy.mode=database` exists) — no recording, no check, no PAM. Revisit recording/check-mode only alongside an IdP and a non-trust identity. Headscale `ssh`-policy support to be verified against the pinned version at implementation time, not before.

## ACL: least-privilege via database policy (landed 2026-10-14)

Previous model: allow-all by absence (no `policy` block = no enforcement). Current: `config.policy.mode: database` + operator-pushed `acl_policy` (tag ownership + inline base, merged server-side). Shape: `group:admins` (today: `anerleon@`) reaches everything; personal SSH `:22` and media (`:4533`/`:8096`) target `tag:server`; everything else default-deny. Users are `username@` references (no IdP claims yet — remap on OIDC day). Extension points, still open: second human identity (additive groups, no rework), `ssh:` rules (PAM verdict). Already landed since this paragraph was first written: exit-node grants (`autogroup:internet`, required for the exit to be usable at all — headscale #3361) and AutoApprover objects (`routes`→`tag:router`, `exitNode`→`tag:exit`); node 4 carries `tag:exit,tag:router`. Rollback: drop `acl_policy` + remove `policy.mode` → allow-all restored; kubectl/exec recovery never traverses the tailnet.

## Backup & restore runbook (automated schedule + manual offsite bundle)

Since T2 (headscale-access) the schedule is automated: `apps/headscale/storage/`
holds two Longhorn RecurringJobs (group `headscale`) — daily local snapshot
retain-7 + weekly S3 backup retain-4 to `s3://athanor-backups/longhorn`.
Standard: `docs/conventions/longhorn-recurring-jobs.md`. The volume joins the
group via one imperative label post-merge (Headscale CR exposes no PVC
annotations; see `odd/tasks/headscale-access.md` L7). The schedule does NOT
replace the manual bundle below (migration/offsite copy) or the drill.

The database mutates only on enroll / key rotation / policy change — the manual
bundle runs on those events (plus monthly).

**0. Probe.** `kubectl -n headscale-system exec sts/headscale-sample -c headscale -- which sqlite3`. If absent, skip to step 4 (Longhorn snapshot path) and file the gap — do NOT install packages into the operator pod.

**1. WAL-safe copy (in-pod).** `kubectl -n headscale-system exec sts/headscale-sample -c headscale -- sqlite3 /var/lib/headscale/db.sqlite ".backup '/tmp/db-backup.sqlite'"`. Never `tar`/`cp` the live file — WAL mode makes hot file copies corruptible.

**2. Extract + verify.** `kubectl -n headscale-system cp headscale-system/headscale-sample-0:/tmp/db-backup.sqlite ./db-backup-YYYY-MM-DD.sqlite` then `sqlite3 ./db-backup-*.sqlite "PRAGMA integrity_check;"` (must print `ok`) and bundle `db-backup + noise_private.key + derp_server_private.key` (never the live keys — copy the same way). Archive mode `0600`.

**3. Encrypt + push off-node.** `rage -r age1awc8zzu0u554z632ksf5cynrgtd2xhndagv7jzvlq4xv9nnxfucqw97j22 -o headscale-backup-YYYY-MM-DD.tar.gz.age <bundle>` then upload to `s3://athanor-backups/headscale/` (same RustFS endpoint/credentials pattern as forgejo backups; credentials via ceremony, never in this doc). Verify the object exists; delete local plaintext. Recipient is the ADR-032 cold-storage recovery key (public half in git — public keys are not secret; private stays in `~/.config/sops/age/` + KeePassXC, never in git). Ceremony recorded 2026-10-29 (rage, not age).

**4. No-sqlite3 fallback.** Take a Longhorn snapshot of the headscale volume (UI/API) — crash-consistent; SQLite replays WAL on open. Weaker than `.backup` (no integrity proof), acceptable interim.

**Restore drill (required, not optional — untested backup is a wish).** After first enrollment: `kubectl -n headscale-system scale sts/headscale-sample --replicas=0`, restore files into the volume, scale back, verify `headscale nodes list` + enroll still works. Manual scale persists until next Flux reconcile — note it, don't fear it.

**Not covered:** point-in-time recovery (snapshots are coarse — accepted per ADR-079 triggers).

## Client scope & onboarding (agreed 2026-10-14)

- **Scope: Linux + Android only.** Windows and iOS are explicitly out — no such devices exist here. TV-class devices (Roku OS) never join the tailnet; they consume over LAN.
- **Version doctrine: last-10 releases, no pinned floor.** Upstream supports the trailing window on every OS; old clients lose capabilities rather than hitting a magic number. Update via channel (mise pin for Linux mgmt hosts, store updates on phones) instead of pinning a minimum.
- **Distribution:** Linux via mise (`aqua:tailscale/tailscale`, exact pin in `mise.toml`); Android via F-Droid (`com.tailscale.ipn`) or Play — either store works, neither changes TLS trust. F-Droid flags a Tracking anti-feature (vendor debug logs): review sharing/analytics settings on install.
- **Enroll flows:** Linux headless `tailscale up --login-server <URL> --auth-key <KEY>` (interactive without key); Android fully in-app (⋮ → Accounts → alternate server + auth key).
- **Prerequisite that matters:** Android requires a publicly-trusted `server_url` (user CAs ignored — tailscale#8085). LAN `.local` + private CA works for Linux with a trust anchor only. Resolved T1 (2026-10-28): the TLD is owned (`athanor.fyi` via Cloudflare) and `server_url` is `https://vpn.athanor.fyi` — phone enrollment off-LAN is unblocked pending reconcile.

## Security posture & future considerations (agreed 2026-10-14)

- **Edge TLS, plaintext inside — by design.** Envoy terminates (OpenBao wildcard on internal, LE wildcard `athanor-public-wildcard-tls` on external — live since the portfolio T11 tunnel era); in-cluster gRPC/HTTP run `insecure` per ADR-019 (no app-layer mTLS anywhere). Cilium transparent encryption is explicitly off (useless on a single node).
- **gRPC `:50443` threat split.** Unauthorized *connect* is blocked (operator-only CNP lane + default-deny). Passive *sniffing* is theoretically open (plaintext on the wire) but requires node compromise — at which point etcd and all Secrets are already owned. Marginal risk ≈ 0 today; the two threats must stay reasoned about separately.
- **API key hygiene.** Sidecar-owned, 90d/10d rotation, Secret-mounted read-only, values never in git. Watch log output (a printed bearer lives up to 90 days).
- **No rate limiting — deliberately.** Single user + internal-only + default-deny = nobody to throttle; DERP DoS mitigation is protocol-inherent (cookies). Revisit with public exposure (Envoy rate-limit filter becomes a phase requirement, not debt).
- **Reopen triggers:** second cluster node (pod traffic crosses LAN in clear Geneve → revisit CNI encryption or TLS); public control-plane exposure (rate limiting + external audit surface); non-trust identity (check-mode/SSH story).

## References

- ADR-045: Kustomize label SSOT and transformer boundary.
- ADR-058: Label SSOT consolidation (supersedes ADR-020).
- ADR-064: Headscale deployment decisions (URL, prefixes, no-OIDC-first).
- ADR-079: Headscale storage strategy (SQLite over PostgreSQL, volume + backup contract).
- `docs/conventions/label-placement-protocol.md`: governance vs. identity vs. functional layers.

## Configuration reference (operator v0.6.1)

|**Configuration Block**|**Production Relevance**|**Senior Audit Question**|
|---|---|---|
|**`spec.config.oidc`**|Links Headscale to your **Kanidm** IAM engine for true Single Sign-On.|Are client scopes (`openid`, `profile`, `groups`) correctly declared to pass identities?|
|**`spec.config.dns`**|Configures **MagicDNS** so your nodes can reach each other using hostnames instead of raw tailscale IPs.|Is the `base_domain` parameter mapped out to match your homelab’s internal zone split?|
|**`spec.config.prefixes`**|Dictates the exact internal IPv4 and IPv6 routing blocks allocated to your WireGuard overlay mesh.|Do these subnets intersect or collide with your existing K3s cluster pod/service CIDRs?|
|**`spec.config.derp`**|Controls Design Encrypted Relay Protocol servers to bypass strict NAT firewalls when direct connections fail.|Should you disable global STUN paths and pin localized relay endpoints for security?|

## Decision: public DNS + TLS via deSEC (DNS01) — SUPERSEDED by the tunnel era

> 2026-10-28: the strategy below is historical. Public DNS is Cloudflare
> (`tofu/cloudflare/`, proxied CNAMEs), edge TLS is the LE wildcard served by
> the gateways, and off-LAN reachability rides the CF tunnel (portfolio T11,
> headscale T1). The deSEC webhook path never became the edge. Kept for the
> reasoning (DNS01 for wildcards, no private-CA distribution), not as a plan.

**Why:** the tailnet control plane (`server_url`) and any future external route need a stable public name plus publicly trusted TLS. deSEC provides both for free: API-driven DNS (dynamic updates included), DNSSEC, and DNS01 challenges for Let's Encrypt — including wildcards, which HTTP01 cannot issue. The documented strategy is public LE certificates with split-brain DNS (Blocky) instead of distributing a private CA to every device (see `infrastructure/controllers/core/security/cert-manager/production/desec-webhook/README.md`).

**Benefits over the alternatives:**
- vs LAN-only names: off-LAN node enrollment and a server URL that survives network moves.
- vs private CA (OpenBao PKI): zero per-device trust installation; universal green lock.
- vs Cloudflare/other DNS APIs: free, API-first, DNSSEC by default, no account lock-in for the zone itself.

**Status (2026-10-11): integration in progress — webhook + ESO live per desec U1 (`odd/tasks/desec-io-integration.md`); issuer pending owned zone (`athanor.fyi` planned). Internal TLS still served by the OpenBao wildcard, untouched.**

**Zone standard (current):** public names follow `<service>.athanor.fyi`, DNS managed by Cloudflare via `tofu/cloudflare/` (proxied CNAMEs to the tunnel); overlay (MagicDNS) names stay provider-free under `ts.athanor.fyi`. The deSEC delegation below is the superseded plan. `dedyn.io` new registrations are suspended upstream and were never used here (verified NXDOMAIN), so no existing name depends on it.

## Functionality: the `HeadscaleUser` email field

**What it does:** in `HeadscaleUser` (`base/headscale-user.yaml`), `username` is the internal key that owns the registered nodes, `displayName` is cosmetic, and `email` is asserted metadata — surfaced in `headscale users list` / admin UI. Headscale never verifies it and sends no mail to it. Without OIDC it has zero functional effect. It becomes load-bearing in two contexts: (a) with OIDC, where the `email` claim maps login → user (auto-match/creation); (b) operationally, as the human contact behind key rotation, node approval, and ACL ownership.

**Why one user is enough here:** every own device (phones, laptop, any Tailscale-capable TV client) enrolls as a *node* under the single `anerleon` user — extra users buy nothing for own hardware. Additional users only pay off as *isolation* between identities (guests, family with restricted ACLs), which additionally needs `policy.mode=database` + `acl_policy` (declared follow-up, not this phase). Devices that cannot run a Tailscale client at all (e.g. Roku OS) never join the tailnet — they consume services over LAN, and their isolation belongs at L2/L3 (dedicated VLAN + firewall + filtered DNS), never in tailnet ACLs. Hand-maintaining real emails in git would build a plaintext PII inventory with no consumer; at OIDC time the IdP becomes the email source of truth instead.

**Decision (2026-10-11): dummy email stands for the single-user use case.** `aner@athanor.internal` (fictional internal domain) stays in `base/headscale-user.yaml`. No real address unless OIDC lands — then the claim-matching address is set in one commit. Never invent PII.
