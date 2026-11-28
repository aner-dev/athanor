# SimpleX relay — public-exposure risk audit

What it would take to put the `simplex` relay pair on the public internet over TLS, what that
buys, what it costs, and why the decision stays **tailnet-only**. Written so ADR-153's successor
(the friend-onboarding ADR, `odd/tasks/simplex-relay-hardening.md` T3) can cite it instead of
re-arguing it.

The answer is a verdict, not a plan: **the relay has no public path today, no public path is
proposed, and every cost below is paid at the moment the first stranger can reach
`192.168.100.246:443`.** Nothing here is applied — the lane is docs-only
(`odd/tasks/simplex-relay-hardening.md` S5), so each defect this audit finds becomes a named task
in a later lane rather than an edit here.

Method: read-only. Repo evidence is cited as `path:line`; live state was read with read-only
`kubectl` against the single-node cluster on 2026-11-28 (branch `docs/simplex-relay-hardening`,
base `forgejo/main` be979de74); the relay's own configuration surface was inspected by reading
**key names only** and by `smp-server --help`, never by printing a value. The queue password, the
CA material and the server address's credential component are named in this document and never
reproduced.

Doctrine this audit applies, never restates: `../adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md`
(CA custody, one VIP per relay, no name, address-as-credential),
`../conventions/raw-tcp-vip-exposure.md` (how a pinned service is exposed),
`../conventions/website-exposure.md` (the public/private split is absolute),
`../conventions/lb-over-nodeport.md` (`athanor-lan-lb-pool`, LB-only),
`../adr/119-identity-plane-authelia-hybrid-sso.md:49` (L4 lanes are outside the identity plane),
`../guides/tailscale-usage.md` (subnet router, grants), `apps/headscale/README.md` (key standard,
ACL landing), `.agents/skills/headscale-operator/SKILL.md` +
`.agents/skills/tailscale-enroll/SKILL.md` (enrollment mechanics),
`~/sysadmin/docs/conventions/anonymity-threat-model.md` (E0–E3, threat ranking, scope boundary).

## 1. The demand, recorded verbatim

**The demand (operator, verbatim, 2026-11-27, `odd/tasks/simplex-relay-hardening.md:18-20` and
`:56-58`):**

> ok, ADR de punta a punta no? tailent only + docs .md de audit de riesgos y demanda de exponer
> el servicio publicamente.

**The question this document answers**, as the lane states it
(`odd/tasks/simplex-relay-hardening.md:49`): should this service be reachable from the public
internet over TLS — is that too much risk — or is the tailnet the better path? What that buys,
what it costs, and what the alternative concretely is.

The demand is recorded as a **question being answered, not as a plan to implement**. Two prior
operator decisions constrain it and are not reopened here:

- **Tailnet-only was already the pilot's decision**, made after reading the tailnet standard
  (`odd/tasks/smp-relay-pilot.md:116-118`): "tailnet-only VIP, no DNS name. Escape hatch
  (raw-TCP frontend on the VPS edge) stays a separate future lane gated on T13 evidence."
- **ADR-153 rejected public exposure for the pilot explicitly** and named the escape hatch as a
  *separate decision* (`../adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md:87-91`),
  with a revisit trigger gated on acceptance evidence plus a network that cannot join the tailnet
  (`:121-122`).

What the demand does **not** state, and therefore is not in evidence: how many people would be
reached, from which networks, by when, and whether any of them can install a VPN client. Those
four numbers decide most of the cost below, and none of them exists (§8).

## 2. What the relay actually is today

Two daemons, two static VIPs, raw TCP, no HTTP anywhere
(`apps/simplex/base/kustomization.yaml:8-19`; `docs/guides/simplex-relay.md:11-18`).

| Daemon | Address the client embeds | Reachable from | Gate in the path |
| --- | --- | --- | --- |
| `smp-server` v7.1.0 | `smp://<fingerprint>:<queue-password>@192.168.100.246:5223` | LAN + tailnet (as `world`, §2.9) | the queue password, nothing else |
| `xftp-server` v7.1.0 | `xftp://<fingerprint>@192.168.100.247:8443` | LAN + tailnet | the pinned CA fingerprint (TLS), nothing else |

### 2.1 Measured, not assumed

```console
$ kubectl -n simplex get svc,deploy
NAME           TYPE           CLUSTER-IP     EXTERNAL-IP       PORT(S)            AGE
service/smp    LoadBalancer   10.43.20.236   192.168.100.246   5223/TCP,443/TCP   2d
service/xftp   LoadBalancer   10.43.5.170    192.168.100.247   8443/TCP           2d
deployment.apps/smp    1/1   1   1   2d
deployment.apps/xftp   1/1   1   1   2d

$ kubectl -n simplex get pvc
smp-config   1Gi  longhorn-strict-local     smp-data   5Gi  longhorn-strict-local
xftp-config  1Gi  longhorn-distributed       xftp-data  5Gi  longhorn-distributed
```

The Service `smp` carries **two ports to the same targetPort**: `5223 → 5223`, and `443 → 5223`
(`apps/simplex/base/smp/helm-release.yaml:196-211`). The `443` alias is not decoration: every
SimpleX client builds contact links as `https://<host>/a#<id>` **with no port**, so a relay that
answers only on `5223` produces invitations the app rejects — measured 2026-11-26, where our
address and our one-time invitation were refused while a public relay's was accepted, the only
difference being the port (`apps/simplex/base/smp/helm-release.yaml:201-207`). Both ports were
found on the VIP off-cluster (`192.168.100.246 443,5223`, `../til/2026-11-26-dark-vip-needs-a-second-probe.md:33-36`)
and both accept TCP (`odd/tasks/cilium-l2-vip-silence.md:127-128`).

The relay is a **single replica with `strategy: Recreate`**
(`apps/simplex/base/smp/helm-release.yaml:40-41`, `apps/simplex/base/xftp/helm-release.yaml:38-39`),
so every restart is a real dark window on the VIP rather than a rolling handover — recorded in the
lane and proven by the L2 watchdog (`odd/tasks/simplex-relay-hardening.md:74-76`).

### 2.2 There is no public surface, by four independent mechanisms

1. **No HTTPRoute, no Ingress, no Gateway attachment.** `apps/simplex/` contains no route file at
   all (`find apps/simplex -type f` → 10 manifests, listed in §References), and the namespace
   deliberately carries **no** `athanor.io/gateway` label, with the reason inline: "raw TCP on a
   VIP — any HTTPRoute/Envoy lane would terminate TLS and break the client-pinned fingerprint"
   (`apps/simplex/base/namespace.yaml:6-9`).
2. **No tunnel hostname.** The single public ingress in this cluster is one Cloudflare Tunnel
   whose entire ingress list is `portfolio.athanor.fyi`, `vpn.athanor.fyi`, `athanor.fyi`,
   `www.athanor.fyi`, then a `404` catchall
   (`apps/portfolio-site/base/cloudflared-config.yaml:17-61`). `simplex` appears nowhere in it.
3. **The VIP comes from a LAN pool.** `lbipam.cilium.io/ips: "192.168.100.246"` +
   `athanor.io/l2-announced: "true"` (`apps/simplex/base/smp/helm-release.yaml:186-195`) is the
   `athanor-lan-lb-pool` mold (`.240–.254`), whose contract is "reachable off-cluster: LAN or
   internet" only in the sense that the *cluster* does not distinguish them — the pool is
   L2-announced onto the LAN segment and nothing in this repo forwards it
   (`../conventions/lb-over-nodeport.md:6-12`).
4. **The home network has no public IPv4 to forward.** The VPS-edge guide records the substrate:
   "En casa, atrás de CGNAT, el SYN moría en el ISP" (`../guides/haproxy-vps-edge.md:49`). There is
   no NAT rule to add because there is no public address to add it to. Public exposure is
   therefore *not* a router setting; it is a new host (or a new provider), by construction.

### 2.3 The L4 policy allows `world` — the LAN is not an authentication boundary

`apps/simplex/base/networking/cnp.yaml:23-51` admits `fromEntities: [world, host]` on `5223`,
`8443` and `443`, with the reasoning inline: the VIP is a LoadBalancer, so LAN traffic arrives as
`world` and **"the tailnet enters over the same VIP, so it is world too"**. Two consequences that
matter for the exposure question:

- Cilium cannot tell a friend's tailnet node from an arbitrary LAN host at L4. Isolation for a
  guest therefore cannot live in the CNP; it has to live in the tailnet ACL (§6).
- The difference between "LAN/tailnet" and "internet" is **reachability, not authentication**.
  Today the only thing standing between any LAN host and queue creation is the password (§5.3).
  Tailnet-only is a reachability decision and this document does not pretend otherwise.

The control port (`5224`, §5.3) is not in the allowed port list, so even if it were enabled the L4
policy would deny it (`apps/simplex/base/networking/cnp.yaml:31-51`).

### 2.4 Egress is denied, and that is load-bearing

"No egress lanes: the `smp` daemon never dials out and the cluster baseline carries DNS"
(`apps/simplex/base/networking/cnp.yaml:11-12`). The pod is non-root, read-only rootfs, all
capabilities dropped, `RuntimeDefault` seccomp
(`apps/simplex/base/smp/helm-release.yaml:30-36,173-181`). This is the honest mitigation that any
public-exposure argument inherits: an inbound parse bug does not come with an outbound channel.

### 2.5 The identity is bound to the address, and the address is bound to a credential

`smp-server init --ip 192.168.100.246 --password "$SMP_QUEUE_PASSWORD" --disable-web -y`
(`apps/simplex/base/smp/helm-release.yaml:91`). The daemon documents what `--ip` means: "Server IP
address, used as Common Name for TLS online certificate if FQDN is not supplied"
(measured: `smp-server init --help` in `deploy/smp`, 2026-11-28). The XFTP release says the same
in its own words: the `--ip` "becomes the certificate CN and the host printed in the client
address" (`apps/simplex/base/xftp/helm-release.yaml:50-52`).

Therefore **moving the relay to a public address is a certificate event**, and the address is
embedded in every client that has ever been onboarded (ADR-153:113-115). The CA can survive — the
pinned fingerprint does not change when the server certificate is re-issued (ADR-153:103-104) —
but every invite string does. "Publish it temporarily" is not available: the address is not a
setting, it is the identity.

### 2.6 The admission model, from the daemon's own documentation

Measured 2026-11-28 in `deploy/smp` (`smp-server --help`, key names only from
`/etc/opt/simplex/smp-server.ini`; values never read into this document):

- `init --no-password` = "Allow creating new queues without password";
  `init --password PASSWORD` = "Set password to create new messaging queues". There is **one**
  such password per relay.
- `[AUTH] create_password` (active in our ini), verbatim from the shipped template: "Use
  create_password option to enable basic auth to create new messaging queues. The password should
  be used as part of server address in client configuration: `smp://fingerprint:password@host1,host2`.
  The password will not be shared with the connecting contacts, **you must share it only with the
  users who you want to allow creating messaging queues on your server**."
- `[AUTH] new_queues` (active): "Set new_queues option to off to completely prohibit creating new
  messaging queues." — the decommission switch, global by design.
- `[AUTH] control_port_admin_password`, `control_port_user_password`, `daily_block_queue_quota`
  (all **commented out** = control port disabled): the only per-queue abuse tool the daemon
  offers, on the separate `5224` listener that our CNP denies.
- `[TRANSPORT] host`: "Host is only used to print server address on start." — the cosmetic field
  behind the startup banner of §5.4.
- `[TRANSPORT] log_tls_errors` is **active**; whether those lines carry peer addresses is unknown
  (§8.3).
- `--daily-stats` ("Enable logging daily server statistics") is **not** enabled. Good: the daemon
  is not building a traffic-stats file today.

ADR-153 already decided the credential class of the address: "The address is a credential. It
embeds the queue-creation password; it never enters git, a transcript, or a log line"
(ADR-153:74-76). That last clause is not currently true (§5.4).

## 3. The threat frame, applied

The frame is `~/sysadmin/docs/conventions/anonymity-threat-model.md`, and it is applied here, not
recited. Three of its rules do real work:

### 3.1 Threat #1 is the network path — and it is the one this question moves

The standard ranks "network-path separation per compartment" first, because "tailnet or host
public-IP egress links them instantly" (threat model, *Threat ranking* #1). Applied concretely:
the relay's network path **is** the operator's public IP, or the VPS's. Exposing the relay
publicly does not create a new anonymity property for anyone — it publishes the one artifact the
standard says links everything.

For a **friend**, the direction is the sharp one. Under public exposure, the relay's node sees
their home IP on every connection; under tailnet-only, it sees a `100.64.0.0/10` node address and
their membership in the operator's inventory. Neither is anonymous. One of them, however, keeps
the friend's ISP-level identity inside the operator's own plane instead of handing it to a relay
log and to whatever watches that path.

### 3.2 This relay is identity-anchored: it is outside the harness, and no claim runs either way

The standard's *Scope boundary* excludes "services anchored to legal identity — … the
human-facing identity-bearing accounts this infrastructure depends on (Forgejo admin, domain
registrar, DNS with billing)". This relay is anchored three ways: a host the operator owns, an
operator identity behind the VPS/domain/billing of `athanor.fyi`, and a physical node in a home.

So the correct statement is a **declaration, not a grade**: the relay sits outside the anonymity
harness by construction. It follows that:

- **No anonymity claim may be made for it** — not "the relay is anonymous because it is
  self-hosted", and not "the relay de-anonymises its users" either. Both are category errors, and
  the standard says so: state the exclusion "so a legitimate non-anonymous service is never
  mistaken for a compliance failure, and a supposedly anonymous one is never excused as one"
  (threat model, *Scope boundary*).
- What **can** be graded is custody and behaviour — what the operator holds, for how long, in
  which store, and who else can reach it. That is the subject of §5.4–§5.5 and the only register
  entry this audit could inform.

### 3.3 E0–E3, applied to every claim in this document

Policy reading maxes out at E2, marketing at E3, and only `pass-e0`/`pass-e1` count as a pass
(threat model, *Evidence grades*, *Ceiling rule*). Grades for the load-bearing claims here:

| Claim | Grade | Basis |
| --- | --- | --- |
| Clients pin the relay's CA fingerprint; `init` runs once; the address embeds the password | **E0** | protocol/artifact verifiable: address format, `init` behaviour, certificate CN (`apps/simplex/base/smp/helm-release.yaml:91`, ADR-153:14-18) |
| `smp` and `xftp` are reachable on `.246`/`.247` from LAN and tailnet, on the ports listed | **E1** | measured 2026-11-28 (`kubectl get svc`); ports `443`+`5223` both accept TCP (`odd/tasks/cilium-l2-vip-silence.md:127-128`) |
| The relay has no public ingress (no route, no tunnel hostname, LAN pool, CGNAT at home) | **E1** | measured by file census + `cloudflared-config.yaml:17-61` + `haproxy-vps-edge.md:49` |
| Queue creation is gated by one server-wide password and nothing else | **E0/E1** | daemon's own `--help` + ini template text, measured 2026-11-28 (§2.6) |
| The queue password reaches the cluster log store | **E1** | measured 2026-11-28: the `start` banner prints the full address; filelog ships `/var/log/pods/*/*/*.log` to VictoriaLogs (§5.4) |
| A tailnet node can reach `.246:5223` once granted | **E1** | `nodes list-routes`: `192.168.100.0/24` Approved and Serving on node 4 |
| Cloudflare's L7 edge cannot carry this protocol | **E1** | measured twice: TS2021 `Upgrade` stripped (`.agents/skills/tailscale-enroll/SKILL.md`, *Failure map*), and ADR-153:87-91 for the tunnel class |
| Cloudflare's own log/retention posture | **E2 at best, not scored** | policy only; nothing here is tested, so nothing here is claimed |
| The VPS provider's flow-log posture | **E3 at best, not scored** | no vendor named, no artifact to test; declared as a dependency in §5.5 |
| "Public relays are safe/unsafe" comparisons anywhere on the internet | **E3** | not admitted as evidence for any decision in this document |

Anything not in that table and asserted below is marked inline, and the unmeasurable remainder is
in §8 rather than assumed.

## 4. What public exposure buys

The honest list is short. Public exposure buys **reach**, and reach only:

1. **A recipient with no client beyond the app.** A friend who will not install Tailscale, will
   not accept a subnet route, and will not keep a VPN profile on their phone can still use the
   relay if its address answers from the open internet.
2. **Works from any network.** No `--accept-routes`, no exit node, no CGNAT, no "the subnet router
   is on the wrong VLAN" class of failure (`../guides/tailscale-usage.md:70,74`).
3. **It behaves like a real service.** The relay becomes reachable the way `smp19.simplex.im` is,
   which is also the only mode in which a *published* SimpleX address is usable by a stranger who
   found it.
4. **It removes one dependency from the operator's own stack**: no headscale grant, no subnet
   router, no tailnet key lifecycle for guests.
5. **It de-couples the relay from the homelab's availability.** A public relay front does not go
   dark when Cilium's L2 announcement, the node, or the tailnet control plane hiccups — though it
   buys a *different* availability dependency (§5.7).

What it does **not** buy, and this is where the demand's framing needs correcting:

- **Not transport encryption.** The relay already terminates its own TLS with a certificate from
  its own CA; clients already pin it. "Internet TLS" is the same TLS, with more listeners. TLS
  quality is not the variable in this decision.
- **Not authentication.** Clients already authenticate the *server* by fingerprint pin. Nothing
  in a public front authenticates the *client* — the password is the only gate, and it is the same
  gate at home (§5.3).
- **Not privacy for the friend.** See §3.1: it moves their ISP identity from the operator's
  inventory into the relay's connection path and into a third party's (the VPS's) forward path.
- **Not discovery.** Being reachable is not being listed; the daemon's listing metadata
  (`--operator`, `--hosting-type`, `--server-country`, `--admin_email`) is exactly the disclosure
  block that makes a relay *look* like a public service, and none of it is set here (§5.5).

## 5. What public exposure costs, argued

The costs below are ordered by how hard they are to undo, not by how alarming they sound.

### 5.1 The first requirement is an address that does not exist

A public relay needs a stable public endpoint: the app's address must answer on `443` (that is why
the alias exists, §2.1) and it must keep answering, because the endpoint is baked into every
invite (§2.5). At home that endpoint does not exist — CGNAT (`../guides/haproxy-vps-edge.md:49`).
So the real options are:

- **A VPS L4 front** (`hosts/vps-edge/`), i.e. a second host with public IPv4, its own OS, its own
  firewall and its own root credential. ADR-153 named this escape hatch and named its cost: "a
  second host to own and secure" (ADR-153:87-91).
- **A Cloudflare Tunnel** — rejected on measured grounds: an L7 tunnel is the component that
  stripped the TS2021 `Upgrade` header and made `vpn.athanor.fyi` unable to complete enrollment
  (`.agents/skills/tailscale-enroll/SKILL.md`, *Failure map*; `../guides/haproxy-vps-edge.md:51`).
  The class of component that loses non-HTTP framing in transit is the wrong class for a raw-TCP
  relay, and Spectrum-style L4 is a paid product with its own terms, not a configuration of what
  runs today.

And the VPS front's public `443` is **already spent**: the edge's nftables file opens exactly one
public port, "the only public service: headscale control"
(`hosts/vps-edge/firewall.nft.template:46`), and the edge "does not see hostnames, routes, SNI
(hoy)" (`../guides/haproxy-vps-edge.md:36-43`). Two independent TLS services on one public `443`
need a demultiplexer; SNI-based demux fails for a client that dials an IP address with no name
(§2.5), which is exactly what this relay is. **A public relay therefore needs its own public
address, not a port on the existing one** — otherwise it needs SNI disambiguation whose
behaviour against an address-only SMP client is untested (§8.4).

### 5.2 Attack surface: a non-HTTP daemon where no WAF, no L7 policy and no identity plane can help

The protocol is opaque TLS carrying SimpleX frames. Every layer this cluster normally uses to
defend an exposed service is structurally inapplicable:

- **No WAF, no managed ruleset, no Bot Fight Mode** — those live at the L7 edge
  (`../conventions/website-exposure.md:78-82`), and the L7 edge cannot carry this protocol (§5.1).
- **No `HTTPRoute`, no `ExternalAuth`** — ADR-119 excludes the L4 lanes because their clients
  cannot present a cookie (`../adr/119-identity-plane-authelia-hybrid-sso.md:49`), and ADR-153
  keeps the relay out on purpose (:71-73).
- **The CNP cannot express "invited host, not stranger"**: `world` covers both (§2.3).

So the entire inbound defence reduces to the daemon's own parser and the pod's sandbox. The
sandbox is genuinely good for a homelab workload (non-root uid 1000, read-only rootfs, `drop: ALL`,
`RuntimeDefault`, no egress — §2.4) and should be stated as the mitigation it is: **the realistic
adversary outcome is not a node compromise, it is a resource and service outcome**. A crafted
input that makes the Haskell daemon allocate, spin or die takes down delivery for every contact on
the relay, at one replica with `Recreate` (§2.1), and nothing in this cluster will bring it back
automatically.

The daemon also ships surfaces this deployment keeps closed on purpose — a control port (`5224`)
with admin/user passwords, a `websockets` transport, `[NAMES]` resolution, Prometheus metrics
(`[STORE_LOG] prometheus_interval`) — and §2.3's policy is what keeps them closed. Public exposure
would create immediate pressure to open at least the control port, because it is the only per-queue
abuse tool that exists (§5.3).

### 5.3 The queue password is the only authentication, and it is one value for everybody

This is the argument that decides the question, and it does not depend on any opinion:

- `create_password` is a **relay-wide** value: "you must share it only with the users who you want
  to allow creating messaging queues on your server" (§2.6, daemon's own text). There is no
  per-friend account, no per-friend quota, no per-friend revocation.
- Granting one friend access means handing over the same credential every other friend holds.
  A leak from **any** one of them is a leak from all, and abuse **cannot be attributed** to a
  friend, because the relay never learns who is who.
- An empty password is refused at init *because* empty means open: the guard in the init container
  is literally written to fail closed rather than "create an open relay"
  (`apps/simplex/base/smp/helm-release.yaml:87-90`).
- Anyone who learns the address can create queues. Measured blast radius for that: the store claim
  is `5Gi` (`apps/simplex/base/smp/helm-release.yaml:232-242`), XFTP is quota'd at `5gb`
  (`apps/simplex/base/xftp/helm-release.yaml:92`). So the abuse ceiling is not "the node's disk" —
  it is **"every friend's delivery stops, and the relay cannot accept new queues, until the
  operator intervenes"**.
- The operator's levers in that moment are: `new_queues off` (global, kills onboarding for
  everyone), block queues through the **disabled** control port with its default quota of 20/day
  (`daily_block_queue_quota`, §2.6), or re-init the relay (which re-onboards every client, §2.5).
  A public relay would have to enable the control port *before* it needed it — that is, add a
  second password-protected admin surface to the thing being exposed.

At LAN/tailnet scale this is acceptable: the set of people who can reach the relay is the set of
people the operator already trusts with the password. On the internet, the address is the only
secret and it is *meant* to be shared.

### 5.4 Metadata custody: the operator becomes the record-keeper for other people's conversations

What the relay necessarily holds, and what that means when it is not only your own devices:

- **Queue store** (`smp-data`, append-only log of every queue): queue identity, message arrival
  and delivery state. Measured: **0 IPv4 literals** in the 85 804-byte store log
  (2026-11-28, `grep -oE` for IPv4 in `/var/opt/simplex/smp-server-store.log`), so the store is not
  itself an address log. It is still a *timing* record of every queue.
- **`[INACTIVE_CLIENTS]`** (`disconnect`/`ttl`/`check_interval` active): the daemon tracks
  per-client session liveness by design.
- **Pod stdout** → cluster log pipeline. The `start` banner prints the complete
  `smp://<fingerprint>:<queue-password>@<host>` address; measured 2026-11-28: of 23 log lines,
  2 contained an IPv4 literal and both are the startup banner (its own VIP), no per-connection
  client address observed in the sampled window.
- **The pipeline that carries it** is cluster-wide and not relay-aware: filelog reads
  `/var/log/pods/*/*/*.log` (`apps/observability/otel-collector/base/helm-release.yaml:122-134`)
  and ships to VictoriaLogs (`:182-214,247-257`) with **7-day retention**
  (`apps/observability/victorialogs/base/helm-release.yaml:50-51`).
- **The network path** (node, host, ISP, and under public exposure a VPS provider) sees L3/L4
  tuples for every connection regardless of what the daemon logs.

Two findings fall out, and neither is a hypothesis:

1. **The queue password is in the cluster log store today.** ADR-153 says the address "never
   enters git, a transcript, or a log line" (ADR-153:74-76); the daemon prints it at `start`, and
   the log pipeline keeps it for 7 days. This is a defect in the *current* posture, discovered
   while answering this question — it is not caused by exposure and exposure would make it worse
   in exactly one way: the password would then be a credential for a service strangers can reach.
   **It belongs to a later lane as a named task (`odd/tasks/simplex-relay-hardening.md` S5), not
   to this document.**
2. **Log-as-identification is already the house rule.** The VPS edge keeps zero per-connection
   logs for this reason: "Un log con IPs es un registro de identificación" and "Contadores sí,
   líneas por conexión no" (`../guides/haproxy-vps-edge.md:55-56`). A public relay whose front
   *does* forward client addresses would be the first component in this repo to break that rule
   by default. The VPS edge as written refuses to forward them ("No PROXY protocol. The client
   address is not forwarded … the price of keeping the edge byte-transparent",
   `hosts/vps-edge/README.md` *Assumptions*). So public exposure through **that** front would
   genuinely *reduce* the operator's own metadata custody — and transfer it to the VPS provider,
   whose log posture is an E2/E3 claim nobody here can test (§3.3). Custody does not disappear;
   it changes owner and leaves the operator's ability to answer for it.

### 5.5 Legal exposure: a lawful demand lands on the operator, and cannot even be scoped

The relay is identity-anchored (§3.2): a physical host, a domain with billing, a named operator.
The operator is therefore the party a demand arrives at, and the party who must answer for
other people's traffic.

What makes the position worse than "I run a small server":

- **The content is not readable, the metadata is.** Clients are end-to-end encrypted, so the relay
  holds ciphertext — that defeats content retrieval (threat model: *Retention versus cryptography*)
  but says nothing about queue ids, timing, connection counts and, absent a byte-transparent front,
  source addresses.
- **A demand cannot be narrowed to one person.** The store holds no queue↔human map: one shared
  password, no accounts (§5.3). Correlating a queue to a person needs timing correlation at
  onboarding — available to the operator in principle, and not something a demand letter can rely
  on. So the only correct answer to "everything you hold about X" is "all queues, or nothing" —
  i.e. the blast radius of one demand is **every friend at once**.
- **There is no policy to point at.** Nothing in this repo publishes usage conditions, retention,
  or an abuse/complaints contact for the relay. The daemon's own configuration template asks for
  exactly that — an `[INFORMATION]` block with `usage_conditions`, `operator`, `server_country`,
  `admin_email`, `complaints_email`, `admin_pgp`, `hosting_type` — and every one of those keys is
  commented out in our ini (§2.6). The daemon is telling us what a public relay is expected to
  declare; we declare nothing because we are not public. That symmetry is the cheapest possible
  proof of what exposure would require.
- **Jurisdiction and retention are unpriced.** No retention window is chosen for the queue store,
  no abuse-handling procedure exists, and no legal entity fronts the service. Under public
  exposure these are not paperwork, they are the answer to a demand (§7).

### 5.6 It ends ADR-153's posture, not just its exposure clause

ADR-153 is not "the internal-URL ADR" — it is a bundle of five decisions, and public exposure
breaks the bundle:

| ADR-153 item | After public exposure |
| --- | --- |
| §3 one static VIP per relay, raw TCP (`:59-66`) | A public address is a *new* endpoint; the VIP becomes the back end, and the public front becomes a second identity-bearing address |
| §4 no DNS name, no Gateway listener (`:67-70`) | Survives only for the back end. The public endpoint needs operational stability the home CGNAT cannot give, so *some* naming/address-management decision reappears |
| §2 CA key outside the cluster, never a Secret (`:55-58`) | Survives, but the front host must be added to the custody story if it ever terminates TLS; a byte-transparent L4 front keeps it intact (`hosts/vps-edge/README.md`) |
| §6 the address is a credential (`:74-76`) | Degrades badly: the credential stops being a private secret and becomes a shared invite, protected by "the address is not published" — a secrecy assumption, not a control |
| §5 identity plane stays out (`:71-73`) | Survives structurally, and that is the problem: there is no compensating control to put in its place |

The escape hatch ADR-153 left open is real and cheap *in the abstract* ("a raw-TCP front end is
its own ADR"). What it is not is compatible with keeping the relay's current cost structure.

### 5.7 Operational: the outage class changes from "mine" to "everyone's"

One replica, `Recreate` (`:40-41`), one node, no HA anywhere in the path. Today a restart is a dark
window that the operator notices (probe + `SimplexRelayDown` /
`SimplexRelayFlapping`, `apps/simplex/base/observability/alert-rules.yaml:27,46`). Under public
exposure the same window is a **public** outage for every friend, with no failover, no rate
limiting in front of it, and no DDoS story: the CNP is default-deny with three open ports and
nothing in this cluster does connection accounting for an external VIP
(`apps/simplex/base/networking/cnp.yaml:27-51`). The alerting that exists tells the operator that
it is broken; nothing here makes it stop being broken.

### 5.8 The house doctrine it would have to amend first

`../conventions/website-exposure.md:12-21` states the split as **absolute**: "Public read-only"
(static, no auth surfaces, no sessions, nothing to steal) or "Private" (`Tailnet ONLY … never a
public route`) — and it closes the temporary lane explicitly: "Publishing a private app
'temporarily' is how credentials leak — the split has no temporary lane."

A public SimpleX relay is neither class. It is a read-write service with a shared credential, no
per-user auth, no abuse tooling and third-party metadata. Under the same document's rule 4, a new
public surface "lands here first as an amendment with its threat sketch (what reads/writes, who
authenticates, blast radius of a bypass) **or it stays private**"
(`../conventions/website-exposure.md:34-36`). This document *is* that threat sketch, and its
conclusion is the second branch.

## 6. The tailnet alternative, with real command shapes

The alternative is not a philosophy, it is one policy entry plus one key — and it is already 90%
wired. Measured 2026-11-28: `athanor-node-01` advertises and has **approved + serving**
`192.168.100.0/24`, so the LAN is already reachable from the tailnet
(`headscale nodes list-routes` → node 4, Approved `192.168.100.0/24`, Serving
`192.168.100.0/24`). What is missing is only the grant: the current policy grants
`group:admins → *` plus four narrow rows for `anerleon@` (`tag:server` on `22`, `4533`, `8096`)
and denies everything else (`apps/headscale/base/headscale-server.yaml:148-160`), and `anerleon@`
is the only human user (`apps/headscale/base/headscale-user.yaml:8`).

### 6.1 The ACL shape: one tag, one destination, one port

The tagged-node pattern (not a second human identity) is what the repo's own extension points
describe (`apps/headscale/README.md:163-165`). Additions, in the two places policy actually lives:

```yaml
# apps/headscale/base/headscale-server.yaml — tag_owners (operator CR field)
    tag_owners:
      "tag:relay-client":
        - group:admins
```

```jsonc
// apps/headscale/base/headscale-server.yaml — spec.acl_policy.inline (strict JSON, jq-validated)
"grants": [
  {"src": ["group:admins"], "dst": ["*"], "ip": ["*"]},
  {"src": ["group:admins"], "dst": ["autogroup:internet"], "ip": ["*"]},
  // NEW — a friend reaches the SMP VIP's two listeners and nothing else
  {"src": ["tag:relay-client"], "dst": ["192.168.100.246"], "ip": ["5223", "443"]}
]
```

Three constraints that make this honest rather than decorative:

1. **Default-deny is what does the scoping.** Because the policy is `mode: database` with an
   explicit grant list, a friend node that appears in the tailnet with `tag:relay-client` and no
   grant can reach **nothing** — not the media ports, not `tag:server:22`, not the exit node, not
   `autogroup:internet` (`apps/headscale/base/headscale-server.yaml:141-160`). Adding one grant
   cannot widen another.
2. **Address scoping depends on `dst` accepting an IP/CIDR under the pinned server (v0.29.4).**
   This repo's policy is the **grants** model, where "`dst` carries the destination and `ip`
   carries ports" (`apps/headscale/base/headscale-server.yaml:126-129`) and the documented `dst`
   values in use are tags/groups/`*`/`autogroup:*`. Whether grants accept a CIDR/IP literal in
   `dst` is **not verified here** (§8.5). If it does not, the same intent has two fallbacks:
   `{"src": ["tag:relay-client"], "dst": ["tag:router"], "ip": ["5223", "443"]}` — port-scoped to
   the subnet router, which is coarser on address and must be tightened by a host firewall rule
   that permits only `192.168.100.246` from `100.64.0.0/10` — or a narrow legacy `acls` entry for
   this one pair, accepting that ACLs are the frozen legacy half of the model.
3. **Both ports, or onboarding silently depends on which string gets pasted.** The Service answers
   on `5223` and on `443`→`5223` (§2.1); the invitation path measured a hard 443 assumption. A
   grant covering only `5223` works for an explicit `smp://…:pwd@192.168.100.246:5223` address and
   fails for an `https://…/a#…` link.

The rest of the friend's cost is zero-manifest: no DNS record (the address is an IP), no split-DNS
entry, no CNP change (`world` already admits the VIP, `apps/simplex/base/networking/cnp.yaml:27-51`),
no new VIP, no Gateway listener.

### 6.2 The preauth-key lifetime rule (and who runs it)

The repo's key standard is not a suggestion: "Personal devices: defaults (single-use, ≤1h expiry).
A leaked key enrolls at most one node inside the hour" (`apps/headscale/README.md:129-133`;
`.agents/skills/headscale-operator/SKILL.md:71-73`). Applied to a friend:

```sh
# HUMAN lane — one key, one recipient, one hour. Never minted or printed by an agent.
kubectl -n headscale-system exec -it sts/headscale-sample -c headscale -- \
  headscale preauthkeys create --user 1 --tags tag:relay-client --expiration 1h
```

- `--user 1` because v0.29.4 takes numeric IDs only; resolve with `users list` first, every time
  (`.agents/skills/headscale-operator/SKILL.md:31-40`).
- `--tags` belongs on the **key**, never `--advertise-tags` on the client — the server rejects
  client-sent tags before any policy check (`.agents/skills/tailscale-enroll/SKILL.md`, *Never-do
  gates*).
- No `--reusable`, no `--ephemeral` for a person's phone: one single-use key, one device.
- The key is bearer material: it is minted by the human, handed over out of band, and never
  logged, pasted or committed. The agent's half is read-only verification
  (`nodes list`, `nodes list-routes`) — the mutating commands are per-case human-authorised
  (`preauthkeys create|expire|delete`, `nodes expire|delete`,
  `.agents/skills/headscale-operator/SKILL.md:76-84`).
- Revocation is a real lever, which the password is not: `preauthkeys expire --id` for unused
  keys, `nodes expire -i <id>` to remove the friend's node. That is per-friend access control the
  SMP protocol has no concept of.

### 6.3 What membership costs the friend

Stated plainly, because it is the price of the alternative and it must not be hidden from them:

1. **A credential on their device.** A node key in `tailscaled`'s state, and a trust relationship
   with *the operator's* control plane. That control plane maps netmaps; the operator is
   effectively their network's administrator while the node exists.
2. **Their node in the operator's inventory.** `headscale nodes list` shows hostname, OS-reported
   name, overlay IP, last-seen and connected state — measured shape on 2026-11-28 (nodes 1, 4, 5,
   6; tagged nodes land under the `tagged-devices` user). The operator learns when the friend's
   phone is online. That is unavoidable in any tailnet and it is *less* than a public relay's
   connection log, but it is not nothing.
3. **One `VpnService` slot.** Android has exactly one, so while the tailnet is up, Orbot cannot be
   (`docs/guides/simplex-relay.md:25`). A friend who routes through Tor cannot have both.
4. **Route acceptance for the whole `/24`.** Reaching `192.168.100.246` means accepting the
   node's advertised subnet route (`../guides/tailscale-usage.md:70,74`), i.e. a routing grant
   broader than "one service". The narrowing has to come from the ACL/host firewall above — the
   friend's own client cannot scope it.
5. **Their network's trust boundary moves.** A compromised friend device is a node inside the
   operator's overlay (grant-limited, not grant-free).

### 6.4 What membership costs the operator

1. Two more policy objects to keep correct, and a policy mistake is silent: default-deny makes a
   broken grant look like "the relay is down".
2. The single-user model ends in practice. `anerleon@` is today the only human user
   (`apps/headscale/base/headscale-user.yaml:8`); a friend is either a second user (an identity
   problem the OIDC analysis already deferred, `apps/headscale/README.md:111`) or a tagged node
   (no user semantics, no per-person attribution). Tagged is the cheaper and more honest shape
   here.
3. Nothing about the relay's own custody story changes — the operator still holds queue metadata
   for the friend's conversations. Tailnet-only reduces *who can reach it*; it does not reduce
   *what the relay knows* (§5.4).

### 6.5 Why this is the decision rather than the compromise

- It keeps ADR-153 intact: same VIP, same pin, same CA custody, same "address is a credential"
  model, and now with a revocation lever the protocol itself lacks.
- It costs one grant, one tag and one one-hour key per friend — versus a VPS, a second public
  endpoint, a certificate/address event (§2.5), an abuse surface with a single shared password
  (§5.3), a metadata custody transfer (§5.4), and an amendment to a convention whose split is
  declared absolute (§5.8).
- It is reversible in one direction and not the other. Removing a grant or expiring a node is
  minutes and touches nobody else; un-publishing a public relay means re-issuing an address every
  friend has embedded and re-onboarding all of them.

## 7. Reversal conditions

**What would reopen the public decision** (each one falsifiable, none of them true today):

1. **A recipient who cannot join the tailnet at all** — no Tailscale-capable device, or a device
   where a VPN profile is administratively forbidden — *and* a stated intent to use the relay with
   them. Requires a named person, not a hypothetical.
2. **A network class where enrollment fails in a way we cannot fix** and which the recipient cannot
   avoid (the enrolment failure map is mostly L7-edge and DNS problems, not policy —
   `.agents/skills/tailscale-enroll/SKILL.md`, *Failure map*).
3. **Scale that outgrows a single-operator inventory** — the point where "who is in
   `nodes list`" stops being answerable by one person.
4. **A published-address requirement**: someone must reach the relay from an address the operator
   *published*, so secrecy of the endpoint is no longer part of the model.
5. **The tailnet control plane itself being the availability suspect** for this service, with
   evidence (not suspicion) that a public front would be more available.

**What must exist BEFORE it reopens** — the ADR that follows can only cite this document if these
are prerequisites, not follow-ups:

1. **A published abuse and retention policy for the relay**, with a complaints contact — the
   daemon's `[INFORMATION]` block (`usage_conditions`, `complaints_email`, `admin_email`,
   `operator`, `server_country`, `hosting_type`) filled in as data, not prose, and a written
   retention window for the queue store that matches what the relays actually keep.
2. **An abuse-response procedure with a lever that is not "turn the relay off"** — i.e. the control
   port (`5224`) enabled with its own credentials, its quota decided, and its own L4 policy row
   *and* its own exposure decision. Today the only per-queue tool is disabled and the only global
   tool is `new_queues off` (§2.6, §5.3).
3. **DDoS and rate handling in front of the listener.** Nothing in this cluster does connection
   accounting for an external VIP (§5.7); a public relay without it is a bandwidth and
   file-descriptor target on a single node.
4. **A legal entity or front that can answer a demand**, plus a jurisdiction decision. The relay is
   identity-anchored (§3.2); a public one needs an addressable operator and an answer to "what do
   you hold, for how long".
5. **Per-user authentication the protocol does not have** — either accept in writing that the single
   shared queue password is the *entire* admission control and that abuse is unattributable and
   unrevocable per-friend, or find a front-end layer that adds per-recipient accounting. Choosing
   the first is legitimate; doing it silently is not.
6. **An address and certificate decision** for the public endpoint: a public address (VPS), the
   certificate CN for it, whether the pin survives (it does, ADR-153:103-104), and how every
   existing invite gets re-issued (§2.5).
7. **A custody decision for the log pipeline**, taken before exposure rather than after: the queue
   password currently reaches VictoriaLogs through the `start` banner (§5.4), and exposure turns a
   log-retention choice into a credential-lifetime choice.
8. **The `website-exposure.md` amendment with its threat sketch**, per that document's rule 4
   (`../conventions/website-exposure.md:34-36`) — same PR as the route, never retroactively.

Until 1–8 exist, the answer to "is public exposure too much risk?" is **yes, and not because the
risk is exotic**: because the service authenticates nobody, one shared password is the whole
admission story, and the operator would own the metadata and the abuse of other people's
conversations with no tool, policy or entity to answer with.

## 8. Declared unknowns

Honest verdicts, not omissions. Each one names what would turn it into evidence.

1. **The scale of the demand.** No number of recipients, target networks or deadline exists
   anywhere in the plan (§1). Every cost above is a function of that number.
2. **Whether the SMP client sends SNI when dialling an address-only relay.** Decides whether one
   public `443` can host both the tailnet control plane and the relay (§5.1). Testable: a TLS
   capture on the relay's listener from a real client.
3. **Whether `log_tls_errors` (active) emits peer addresses**, and whether any other daemon log
   line carries a client IP. The sampled window was 23 lines with no client address, which is a
   sample, not a proof. Testable: raise `--log-level`, capture one connection.
4. **Whether grants in the pinned headscale (v0.29.4) accept an IP/CIDR in `dst`**, which decides
   between the precise ACL shape and the tag-router + host-firewall fallback (§6.1). Testable
   against `policy check` on the pinned server.
5. **Whether a certificate whose CN is a public IP is accepted by the client when the address in
   the invite differs from the CN** — i.e. whether the VPS escape hatch is a re-link event or a
   full re-onboarding event (§2.5). Upstream behaviour; nobody here has measured it.
6. **How a contact's client obtains the relay's queue password** (whether it travels inside a
   published user address, or is configured per client). The consequence is measured — one
   relay-wide value, no per-friend revocation (§5.3) — but the mechanism is not, and it decides
   how far a single leaked address travels.
7. **The router/firewall plane at home is not in this repo.** "There is no port forward" is inferred
   from the CGNAT record (`../guides/haproxy-vps-edge.md:49`) and the absence of any forwarded
   service, not from reading the router.
8. **VictoriaLogs content was not queried.** The pipeline shape is measured (filelog → otlphttp →
   `vlogs-server`, 7-day retention) and the banner line exists in the pod log; whether the shipped
   copy is queryable today requires a credentials path this audit was not authorised to use.
9. **The VPS edge is artifacts, not a running service.** `hosts/vps-edge/` is the template set for
   the planned public face of headscale (`../guides/haproxy-vps-edge.md:59-67`); its current live
   state was not measured here, so its bandwidth, provider terms and flow-log posture are all
   **E3/unknown**, and none of them are claimed.

## References

- `odd/tasks/simplex-relay-hardening.md` — the lane (S1, S5, S6, T2), the demand verbatim, L2-L3.
- `odd/tasks/smp-relay-pilot.md` — the pilot's S5 exposure decision, L6, T5/T6 CA ceremonies.
- `../adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md` — the posture this audit defends.
- `../adr/119-identity-plane-authelia-hybrid-sso.md:49` — L4 lanes stay out of the identity plane.
- `../conventions/raw-tcp-vip-exposure.md`, `../conventions/lb-over-nodeport.md`,
  `../conventions/website-exposure.md`, `../conventions/certificate-authority-classes.md`.
- `../guides/simplex-relay.md` — operator runbook, address table, "no public path", one VpnService.
- `../guides/tailscale-usage.md` — subnet router, grants, road access.
- `../guides/haproxy-vps-edge.md` + `hosts/vps-edge/` — the L4 escape hatch, its CGNAT rationale,
  its no-logs/no-PROXY stance, and its already-spent public `443`.
- `apps/simplex/` — `base/{namespace,kustomization}.yaml`, `base/{smp,xftp}/helm-release.yaml`,
  `apps/simplex/base/networking/{cnp,external-secret}.yaml`, `apps/simplex/base/observability/*`, `apps/simplex/production/kustomization.yaml`.
- `apps/headscale/base/headscale-server.yaml`, `apps/headscale/base/headscale-user.yaml`,
  `apps/headscale/README.md` — policy, the single user, the key standard.
- `apps/portfolio-site/base/cloudflared-config.yaml` — the only public ingress, in full.
- `apps/observability/otel-collector/base/helm-release.yaml`,
  `apps/observability/victorialogs/base/helm-release.yaml` — where container logs go and for how long.
- `docs/research/simplex-relay-workload-analysis.md:108-111` — the address-as-credential finding.
- `docs/research/simplex-relay-backup-audit.md` §6.4 — the same credential in the backup lane.
- `~/sysadmin/docs/conventions/anonymity-threat-model.md` — E0–E3, threat ranking, scope boundary.
- `.agents/skills/headscale-operator/SKILL.md`, `.agents/skills/tailscale-enroll/SKILL.md` —
  enrollment mechanics, key standard, read-only vs mutating split.
