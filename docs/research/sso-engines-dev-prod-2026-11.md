# SSO engines: Kanidm vs Authelia vs Authentik vs Keycloak — dev/prod usage reference

Date: 2026-11-12. Scope: homelab `feat/sso-authelia` decision support.
Question: should `feat/sso-authelia` be wiped for Kanidm + oauth2-proxy?
Short answer: **no** — see §5. This doc validates a DeepSeek-side analysis
point by point (§1), then ranks the four engines by real-world usage (§2–§4).

Related: `docs/adr/119-identity-plane-authelia-hybrid-sso.md` (decision),
`odd/tasks/sso-authelia.md` (slice state), `docs/conventions/ui-authentication.md`.

## 1. DeepSeek claim check vs. this worktree

### 1a. "Kanidm is a fuller identity platform (LDAP, RADIUS, SSH keys, PAM)" — TRUE, but out of scope

Kanidm is an IdM first: OIDC/OAuth2 provider plus passkeys/WebAuthn, Unix
integration, SSH key distribution, and a read-only LDAP gateway for legacy
apps. Administration is primarily CLI; a web UI covers self-service. Authelia,
by contrast, is a forward-auth gateway that also became an OpenID Certified
provider (May 2025): it checks credentials against a YAML file or an LDAP
directory, it does not *serve* LDAP/RADIUS/PAM itself.

Verdict for this repo: correct fact, wrong fight. S1 asks for "one
verification step opens every UI" on `*.athanor.local`, not for Unix/PAM/RADIUS.
ADR-119 already priced this: Kanidm's IdM richness buys nothing for the
arr-wave UIs, while its missing edge half costs a whole second component.

### 1b. "oauth2-proxy token architecture has a smaller blast radius than Authelia's root-domain cookie" — ATTRIBUTED, with the maintainer's own words

This is the strongest DeepSeek point and it is genuinely Kanidm-side: on
`kanidm/kanidm#2774`, maintainer Firstyear (2024-05-21) writes that a single
cookie authenticating every subdomain is "a terrifyingly huge blast radius if
that was ever disclosed", versus OIDC tokens bound to a specific client where
"disclosure of one token doesn't impact other services". Maintainer yaleman
adds the design objection: there is no RFC/spec for forward-auth to target,
and "Kanidm doesn't use/support cookie authentication, let alone setting a
root-domain cookie, so that's another change to the *entire* architecture".

Two corrections to the DeepSeek wording:

- The cookie critique applies to Authelia's *forward-auth session* design, not
  to its OIDC half: OIDC-native apps (Grafana, Forgejo in our S3) get
  per-client tokens either way. ADR-119 §6 accepts the 403-everywhere failure
  mode explicitly; the mitigation is route-scoped GitOps revert (break-glass),
  not a smaller blast radius.
- `oauth2-proxy` **does** support forward-auth mode (nginx `auth_request`,
  Traefik `forwardAuth`); the issue thread corrects the original reporter's
  claim that it does not. So "Kanidm + oauth2-proxy" is a workable edge shape —
  it is just a two-process shape (IdP + gate) where Authelia is one process
  serving both `/api/authz/ext-authz` and OIDC.

Sources: `kanidm/kanidm#2774` (full thread, comments 2024-05-16→2024-06-12);
`kanidm/kanidm#2407` (Traefik/header-auth request); Kanidm official
`examples/kubernetes_ingress.html` (Kanidm + oauth2-proxy + nginx
`auth-url`/`auth-signin` annotations — the documented k8s pattern).

### 1c. "Kanidm needs oauth2-proxy alongside, an extra moving part" — TRUE, and decisive on Cilium

Confirmed by Kanidm's own docs: the Kubernetes ingress example deploys
`oauth2-proxy` as the OAuth2 client with nginx subrequest authentication
(`--provider=oidc`, `--oidc-issuer-url=https://<KANIDM>/oauth2/openid/<RS>`,
cookie secret, per-resource OAuth2 client + scope mapping). Community middleware
(`espresso-lab/oidc-forward-auth-middleware`, referenced with approval in
#2774) exists precisely because Kanidm has no native forward-auth endpoint.

For this repo the cost is concrete, not abstract: the proven pattern is Cilium
1.20.4 `ExternalAuth` HTTPRoute filter → Authelia `ExtAuthz`
(`helm-release.yaml:130-138`, ADR-119 §4). oauth2-proxy "is not an `ExtAuthz`
implementation either" (ADR-119 Considered Options) — swapping engines means
re-proving a different hop on a Cilium feature that merged 2026-05-21 and is
unproven until the k3d 200/302/401/403 matrix runs (T9d).

### 1d. "Authelia is purely declarative; Kanidm is CLI-driven, less GitOps-friendly" — TRUE with one nuance

Authelia: one YAML file, `access_control` with `default_policy: deny`, users
file projected by ESO from OpenBao (ADR-088). Fits Flux + SOPS exactly.

Kanidm: users, groups, and OAuth2 resources are created via the Kanidm CLI;
maintainers confirm "we don't support declarative credential configuration"
(discussion #3664) and secret provisioning (admin passwords, oauth2 basic
secrets) is a tracked gap (issue #1747). Declarative paths exist but none is
house standard: NixOS module provisioning (`services.kanidm.provision`),
third-party `oddlama/kanidm-provision` (needs patches for basic secrets), and
the `Kaniop` Kubernetes operator (GitOps via CRs — persons, groups, OAuth2
integrations — with Kanidm remaining the database of record). Adopting any of
them adds an operator/patcher to the single-node failure story.

### 1e. "Smaller community / fewer tutorials" — TRUE, measured

The cited homelab ADR (radicle `sso-stack.md` decision record) rejects Kanidm
with exactly: "no [forward-auth built in] … and a smaller community / fewer
integration tutorials than Authelia or Authentik". The forward-auth matrix in
that record is: Authelia yes (caddy `forward_auth` endpoint), Authentik yes
(embedded outpost), Kanidm no, Keycloak no, Zitadel no.

## 2. Usage reference: which engines are actually used where

Stars are orientation only (May–Oct 2026 snapshots across sources; they move):
Keycloak ~34k, Authelia ~26–28k, Authentik ~20–22k, Kanidm ~5.5k. The ordering
is stable across every source fetched: Keycloak > Authelia > Authentik ≫ Kanidm.

| Engine | What it is | Where it wins (dev/prod) | Weight / shape | Protocols |
| --- | --- | --- | --- | --- |
| **Keycloak** (Java/Quarkus, 2014, Apache-2.0, CNCF Incubating since 2023-04) | Enterprise IAM: realms, federation, brokering, authz services (UMA 2.0) | **Prod enterprise**: multi-tenant SaaS, AD/LDAP federation, identity brokering, KRITIS with RH support. Dev: overkill for a homelab | Heavy: ≥1.25 GB RAM base (10k sessions), typically 2–4 GB prod; ~253 MB image; JVM tuning is ops work | OIDC, SAML (provider + broker), LDAP-fed, Kerberos, SCIM via ext |
| **Authentik** (Python/Django + TS, 2018, MIT core + commercial EE) | Self-hosted Okta: visual flow engine, app proxy via embedded outpost | **SMB prod + advanced homelab**: mixed app portfolios, legacy apps needing proxy, conditional access, GDPR-no-US-cloud | Medium: ~150–350 MB stack (server + PG; no Redis since 2025.10); idle ~1 GiB measured in one bench vs Authelia 56 MiB | OIDC, SAML, LDAP (outpost), SCIM, RADIUS, Kerberos |
| **Authelia** (Go, 2016, Apache-2.0, OIDC-certified 2025-05) | Forward-auth gateway + OIDC provider in one binary | **Homelab/small dev prod**: 3–10+ web apps behind Traefik/Nginx/Caddy, MFA at the edge, one YAML | Light: ~25 MB image, ~25–56 MiB idle single container; login peak ~600 MiB in one bench; 5 GHSA advisories ever (0 critical) | OIDC (certified), forward-auth / ext-authz / auth-request; LDAP as *backend*; no SAML provider, no LDAP server, no SCIM/RADIUS |
| **Kanidm** (Rust, ~2020, MPL-2.0) | Correctness-first IdM: passkey-first, Unix/SSH/LDAP-gateway | **Niche prod**: small-biz / infra shops that want Unix + LDAP + OIDC from one Rust core. HomelabIdM niche | Light core, caching trades RAM; CPU needs x86_64_v2 / ARM neon; k8s edge needs oauth2-proxy alongside (Go, MIT, ~128 MB min) | OIDC, LDAPS gateway, RADIUS, SSH distribution; **no** native forward-auth — edge via oauth2-proxy or third-party middleware |

Benchmarks (same-host, cited for shape not gospel): ComputingForGeeks 2026-10
(Keycloak 539 MiB / Authentik 715 MiB / Zitadel 214 MiB / Authelia+LDDAP 70 MiB
idle, all containers); selfhostbench 2026-11-08 (Authentik idle ~1 GiB vs
Authelia 56 MiB). Kanidm has no same-bench row; its docs warn it "extensively
uses memory caching". CVE posture per authhost 2026-05: Authelia 5 (0
critical), Authentik 26 (5 critical), Keycloak 50+ (broad scope, long history).

Enterprise ranking (prod): **Keycloak > Authentik > Authelia > Kanidm**.
Homelab/dev ranking (small teams, edge-auth need): **Authelia ≈ Authentik >
Kanidm (IdM niche) > Keycloak (too heavy)**. Kanidm's correct comparison set
is "replace OpenLDAP/FreeIPA", not "replace the edge gate".

## 3. What the worktree already decided (so this is not re-litigated per app)

ADR-119 picks Authelia 4.39.x (chart `authelia 0.11.22`) as the single identity
plane, hybrid by app capability and uniform by policy: OIDC-native where the
app speaks it (Forgejo, Grafana), `ExternalAuth` filter at the edge everywhere
else, one `access_control`, `default_policy: deny`, cookie domain
`athanor.local`. Rejected with reasons: Authentik (mandatory PG → CNPG + backup
lane + second failure domain), Keycloak 26.8 + oauth2-proxy (no forward-auth
surface → second component, heaviest), Zitadel/Kanidm + oauth2-proxy (same
structural ground: the hybrid's point is one process behind one policy),
oauth2-proxy + any IdP (redirect/cookie semantics in a third component, not an
`ExtAuthz` impl), no-SSO status quo (arr wave × ~13 multiplies the per-app tax).

Slice state (`odd/tasks/sso-authelia.md`): T1 (ADR), T2 (deployment authoring:
L1/L2/L3 green, dry-run admission of all four objects under PSS restricted),
T7 (conventions + runbook docs + vocabulary), T9a/T9b (contract + material
landed, `validate-secrets-contract.sh` PASS, `bao:audit --live` 0 errors) are
done. Open: T3 (filter template per route + 9091 lane), T4/T6/T10 (pilots +
rollout), T9d (live runtime proof + break-glass drill — needs the live
cluster; the k3d lane honestly cannot prove pod boot/ESO/SQLite).

## 4. Cost of wiping the slice for Kanidm + oauth2-proxy

1. Discards landed, audited work: 22 files (+1142/-2 at slice-1 measurement),
   ADR-119, `apps/authelia/` (14 files), CNP + ReferenceGrants + 9091 lane
   edit, ESO contract entries + six live properties, two conventions + runbook.
2. Replaces a one-process hybrid with a two-process chain (Kanidm IdP +
   oauth2-proxy gate per host/ingress) that matches neither the Cilium
   `ExternalAuth` pattern already admitted nor the SOPS/ESO contract shape.
3. Reintroduces per-app OIDC client + scope-mapping + cookie-secret plumbing
   for every UI that has no OIDC today (vmui, vmagent, hubble-ui,
   flux-operator, blocky, longhorn, rustfs) — the exact retrofit S6 sequences
   *after* the engine precisely to avoid.
4. Adds an IdM feature set (Unix/PAM/RADIUS/SSH) the request never asked for,
   with CLI-first administration that breaks the Flux-declarative flow unless a
   non-house operator (Kaniop) or patcher is adopted.

## 5. Verdict

**Do not wipe `feat/sso-authelia`.** The DeepSeek analysis is directionally
right on all five technical points (§1) and still recommends the wrong action
for this repo: every Kanidm advantage it names lives outside S1–S7, and every
cost it names lands directly on the slice's critical path. Keep the Authelia
hybrid; finish T9d on the live cluster (engine answers → pilots → drill), then
bind arr UIs at creation.

Revisit trigger (already in ADR-119): if the edge half is ever declared
unnecessary — every protected UI speaks OIDC natively and no filter remains —
re-open the bake-off with Kanidm as the Rust-footprint candidate against
Authelia's OIDC half. Until then, Kanidm + oauth2-proxy is more moving parts
for less coverage.

## Sources

- Kanidm forward-auth request: `kanidm/kanidm#2774` (Firstyear blast-radius
  comment 2024-05-21; yaleman no-spec/no-cookie-architecture comments;
  `espresso-lab/oidc-forward-auth-middleware` community shim).
- Kanidm header-auth/traefik: `kanidm/kanidm#2407`.
- Kanidm k8s pattern: `kanidm.github.io/kanidm/stable/examples/kubernetes_ingress.html`
  (oauth2-proxy Deployment + nginx `auth-url`/`auth-signin` annotations).
- Kanidm declarative gaps: discussion #3664 (no declarative credentials),
  issue #1747 (secret provisioning), `NixOS/nixpkgs#251598` +
  `oddlama/kanidm-provision`, `pando85` Kaniop operator docs.
- Comparisons: authhost `authentik-vs-authelia-vs-keycloak` (2026-05-06:
  stars/RAM/CVE/table); ComputingForGeeks `keycloak-vs-authentik-vs-zitadel-vs-authelia`
  (2026-10-07: idle/stack/CPU numbers); selfhostbench `authentik-vs-authelia`
  (2026-11-08: 1 GiB vs 56 MiB idle); selfhosting.sh, OSSAlt, managed-keycloak.ch,
  revisit.tech (CNCF/keycloak-26.8 notes); selfhostindex (Kanidm, oauth2-proxy
  128 MB min); GitTrend (Kanidm ~5.5k stars); radicle `sso-stack.md` (homelab
  forward-auth matrix + "smaller community" verdict).
