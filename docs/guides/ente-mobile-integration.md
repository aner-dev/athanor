# Reach self-hosted Ente Photos from Android — set the endpoint before you sign in

**Decision:** scope is Android only (no iOS device will exist here); the phone must be given the self-hosted server endpoint through Ente's developer settings, and that endpoint must be verified from the phone before sign-in or recovery. The endpoint is Tailnet-only. This is a progressive, static WHAT reference; the repeatable HOW lives in `.agents/skills/ente-operator/SKILL.md`.

## Quick path

1. Install Ente Photos on Android and open the onboarding screen.
2. Tap it **7 times** to open developer settings.
3. Enter the self-hosted server endpoint: `https://ente-api.athanor.local` (post-install docs: [https://ente.io/help/self-hosting/installation/post-install/](https://ente.io/help/self-hosting/installation/post-install/)).
4. Verify the endpoint from the phone (it must resolve and respond over the tailnet) **before** sign-in or recovery.
5. Only then sign in with the self-hosted account's own password and recovery key.

## Details

| Item | Rule | Evidence |
| :--- | :--- | :--- |
| Platform | Android only; no iOS recommendation or device | Feature spec S2 (user decision) |
| API endpoint | `https://ente-api.athanor.local`, root paths, single DNS label | `apps/ente/base/networking/route-api.yaml`; `docs/conventions/dns-subdomains.md` |
| PC client | The **desktop app**, pointed at `https://ente-api.athanor.local` — not a browser tab. The browser build is out of scope for this slice (ADR-149 amendment: the image needs root and the namespace enforces `restricted`) | `.agents/skills/ente-operator/SKILL.md` |
| Health route | `GET /ping` on `:8080`; there is **no** `/health`; `/metrics` is a separate listener on `:2112` | server/cmd/museum/main.go (upstream) (upstream) |
| Developer settings | 7 taps on onboarding → enter endpoint | [Post-install](https://ente.io/help/self-hosting/installation/post-install/) |
| Account | Self-hosted identity is a **separate account** even with the same email | Curated caveat, [post-install](https://ente.io/help/self-hosting/installation/post-install/) |
| Object URLs | Museum embeds the S3 `endpoint` in presigned URLs, so it must reach **both** Museum and the phone | [Object storage](https://help.ente.io/self-hosting/administration/object-storage) |
| S3 endpoint | `https://s3.athanor.local` → internal gateway → `rustfs:9000`; `s3.<dc>.region` is **required** (`us-east-1`; SigV4 fails `MissingRegion` when empty) | `apps/ente/base/networking/route-api.yaml`, `infrastructure/controllers/extended/storage/rustfs/base/networking/route-s3.yaml`, `s3config.go` (upstream) |
| CORS | Bucket `cors.json` with the right `AllowedOrigins`; newer builds allow `Content-MD5` | [Object storage](https://help.ente.io/self-hosting/administration/object-storage) |
| Exposure | Tailnet only, no public HTTPRoute | `docs/conventions/website-exposure.md`, ADR-052 |
| Phone transport | Tailnet enrollment via Headscale (`http://192.168.100.244` on LAN, not the CF-tunnelled URL) + subnet routes accepted | `.agents/skills/tailscale-enroll/SKILL.md`, `docs/til/2026-11-24-tailscale-mobile-enroll-discriminators.md` |
| Phone TLS trust | The internal wildcard is issued by the Athanor Root CA, and **Ente's Android app trusts user certificates** (`network_security_config.xml` → `<certificates src="user" />` in the base-config), which most Android apps do not. Install the CA as a user certificate on the phone; verified in the app's own source, so it is not an assumption. | `ente-io/ente` `mobile/apps/photos/android/app/src/main/res/xml/network_security_config.xml`; issuer `infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-internal.yaml` |
| Phone DNS | The tailnet delegates `athanor.local` to Blocky (`192.168.100.242`) as **split-DNS**: only that domain is queried through the tunnel, device DNS stays primary for everything else, so no internal name is published | `apps/headscale/base/headscale-server.yaml` → `dns.nameservers.split.athanor.local`, `override_local_dns: false` |

Provider caveats below are recorded from the cited URLs; exact upstream wording was not re-fetched, so only the quoted literals (`OBJECT_SIZE_FETCH_FAILED`, `AllowedOrigins`, `Content-MD5`, `apps.*`) are treated as verbatim. Anything else is marked unknown.

## Why the endpoint is the first check

The 7-tap developer setting is the only way this app learns about a non-hosted server. If the endpoint is wrong, sign-in and recovery flows fail in ways that look like credential problems. Verify from the phone itself (browser fetch of the endpoint, then the app), not just from the cluster: a server-side `curl` success does not prove the phone can reach the same URL.

Before the app is touched, the phone must satisfy four things, in this order, and a phone browser opening `https://ente-api.athanor.local/ping` returning `200` is the proof that all four hold:

1. **Enrolled in the tailnet** (Headscale, LAN control URL) — enrollment is not access on its own.
2. **Subnet routes accepted**, so the LAN address behind the endpoint is reachable off-LAN.
3. **DNS**: `athanor.local` is delegated to Blocky by the tailnet as split-DNS, so the name resolves over the tunnel without publishing anything; nothing to configure on the phone beyond accepting tailnet DNS.
4. **The Athanor Root CA installed as a user certificate**, so TLS validates. Ente opts into user CAs; the failure mode if the CA is missing is a TLS error that the app renders as a generic connectivity problem.

The endpoint is also load-bearing server-side: Museum dials the same `https://s3.athanor.local` to store and serve objects, and the path leaves the pod for the internal gateway VIP. That is a second, independent network lane from the direct pod→rustfs path in ADR-052 — see the operator skill for the two lanes and their CNP rules.

## Gotchas

| Symptom / caveat | Cause | Action |
| :--- | :--- | :--- |
| "I used my usual email, why is my library empty?" | The self-hosted identity is a **separate account** even when the email matches; it has its own password and recovery key ([post-install](https://ente.io/help/self-hosting/installation/post-install/)). | Use the credentials created on this server; never reuse the hosted password (R1 in `~/sysadmin/docs/conventions/anonymity-threat-model.md`). |
| Silent failure with `OBJECT_SIZE_FETCH_FAILED` | Museum embeds the S3 `endpoint` in presigned URLs, so it must be reachable from **Museum and the phone**. | Use the Tailnet-resolvable endpoint, never `localhost`. |
| Every object request fails with `MissingRegion` | `s3.<dc>.region` unset; AWS SDK v1 signs SigV4 and refuses to sign without a region | Set `ENTE_S3_B2_EU_CEN_REGION` (`us-east-1` here; RustFS ignores the value). |
| Pod restarts every ~90 s with no useful log | Probes pointed at a route that does not exist (`/health`) | Probe `/ping`; `/ping` is a DB ping, so it also proves the CNPG lane. |
| Browser/app rejects object fetches | CORS needs the correct `AllowedOrigins`; newer builds allow `Content-MD5` | Align the bucket `cors.json` with the endpoint origin and build; per-build requirement is *unknown*. |
| Albums or shares misbehave | Album/share endpoints need `apps.*` config | Deferred explicitly for this slice: `apps.*` stay at hosted defaults, so public-album sharing is unavailable. |

## Exposure and network shape

The endpoint follows the house split in `docs/conventions/website-exposure.md`: private apps are **Tailnet only**, with no `external-gateway` parentRef and no `*.athanor.fyi` hostname. Any Cilium Network Policy change must go through the Gates in `.agents/skills/design-cilium-policy/SKILL.md`; Kustomize is the label SSOT (ADR-045), so no duplicate labels. S3 client labelling is the ADR-052 two-layer contract. Blobs belong in `athanor-vault`, never `athanor-media` (ADR-047:16-17); see the [backup strategy](ente-backup-strategy.md).

## Skill

The HOW is now an agentic skill: `.agents/skills/ente-operator/SKILL.md` (env contract, the two S3 lanes, registration flip, verification commands). This document stays the WHAT; the skill never restates these tables.

## Unknowns

- Exact label text and tap behaviour of the onboarding screen across app versions (only the 7-tap count is supplied).
- Whether `Content-MD5` is mandatory or optional in the deployed Museum build.
- Exact `apps.*` keys; out of scope for this slice by decision, not by omission.

## Checklist

- [ ] Ente Photos installed on Android; iOS explicitly out of scope.
- [ ] 7 taps opened developer settings and `https://ente-api.athanor.local` was entered.
- [ ] Endpoint verified from the phone before sign-in/recovery.
- [ ] Self-hosted **separate account** is used, with its own password and recovery key.
- [ ] Endpoint is Tailnet-only; `localhost` is not used; bucket `cors.json` `AllowedOrigins` reviewed.
- [ ] No manifest, label or policy value was authored by this documentation step.

## Next step

Read [ente-multi-user-setup.md](ente-multi-user-setup.md) before adding family members, and [ente-backup-strategy.md](ente-backup-strategy.md) before relying on recovery.
