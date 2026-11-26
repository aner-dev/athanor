---
name: ente-operator
description: >
  Trigger: ente, ente photos, museum, ente-api.athanor.local, ente desktop client,
  ENTE_ S3 endpoint, presigned URL failing, OBJECT_SIZE_FETCH_FAILED, MissingRegion,
  registration flip, ente-db backups. Operator knowledge for the self-hosted Ente
  Photos deployment in this homelab: the verified Museum env contract, the two
  S3 lanes, health/metrics routes, onboarding order and the restore-drill gate.
  Use when a task touches `apps/ente/`, an Ente client that cannot reach the API,
  or Ente object-storage errors.
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Ente Photos operator (athanor)

Load this before touching `apps/ente/`. It carries only facts verified against
upstream source, the pinned images or this repo — anything unproven is marked so.

## What is deployed

| Piece | Where | Notes |
| :--- | :--- | :--- |
| Museum (Go API) | `apps/ente/base/helm-release.yaml` controller `museum` | listens `:8080`; metrics on a **separate** `http.Server` at `:2112 /metrics` |
| Desktop client | *not deployed* — the user's own machine | Ente desktop accepts a custom server like the Android app, and it is the only client that exports |
| Postgres | `apps/ente/base/storage/cluster-postgresql.yaml` | CNPG `ente-db`, 1 instance, `longhorn-strict-local` (ADR-145), Barman only, 30d |
| Secrets | `apps/ente/base/security/*.yaml` | 4 ESO refs: `ente-db`, `ente-secrets`, `ente-s3`, `ente-backup` |
| Route | `apps/ente/base/networking/route-api.yaml` | `ente-api.athanor.local` → `ente-museum:8080`. One hostname on purpose: the browser client is out of scope (ADR-149 amendment). |
| S3 route | `infrastructure/controllers/extended/storage/rustfs/base/networking/route-s3.yaml` | `s3.athanor.local` → `rustfs:9000`, lives in ns `rustfs` |
| Policy | `apps/ente/base/networking/cnp.yaml` | gateway ingress `:8080`; CNPG `:5432`; S3 endpoint `:443` |

## Client matrix (what to point where)

| Client | Runs where | Endpoint | Verdict |
| --- | --- | --- | --- |
| **Android app** | the phone | `https://ente-api.athanor.local` via 7-tap developer settings | **Client of record.** Holds the recovery key; anything proven about uploads or restore is proven here |
| **Desktop app** | the operator's own machine | same endpoint, same server setting | **The PC client.** Also the only client that exports (`ente photos export`) |
| **Browser build** (`ghcr.io/ente/web`) | a cluster Deployment | would need `photos.athanor.local` + `ENTE_API_ORIGIN` | **Not deployed.** Root-requiring image under `restricted` PSS, and its differentiators are hosted-coupled — see ADR-149's amendment |

Do not answer "how do I use Ente on my laptop" with a container. The desktop app
is the answer, and it costs the cluster nothing.

## The env contract (why env and not `museum.yaml`)

Configuration is `ENTE_*` env, never a mounted file: upstream documents
`museum.yaml` as a **relative** path and states no absolute default, so any
mount path is an unverified WORKDIR assumption. Viper's key replacer maps `.`
and `-` to `_`, which is why `s3.b2-eu-cen.bucket` becomes
`ENTE_S3_B2_EU_CEN_BUCKET`.

Non-negotiables, each learned from a real failure:

- `ENTE_DB_SSLMODE=require` (human decision; CNPG serves TLS, libpq `require`
  encrypts without CA/MITM protection, no `sslrootcert` exists in this repo).
- `ENTE_S3_B2_EU_CEN_REGION` is **mandatory**. `s3.<dc>.region` goes straight
  into `aws.Config.Region`; SDK v1 signs SigV4 and fails `MissingRegion` with
  the shipped empty default. RustFS ignores the value, so use the house
  `us-east-1`.
- `ENTE_S3_B2_EU_CEN_ENDPOINT=https://s3.athanor.local` — the same string is
  embedded into presigned URLs handed to phones, so it must be
  client-reachable. Never a cluster-local name, never `localhost`.
- `ENTE_S3_USE_PATH_STYLE_URLS=true`; `ENTE_S3_ARE_LOCAL_BUCKETS=false`.
- `b2-eu-cen` is a fixed config key name, provider-agnostic — do not "fix" it.
- Secrets are per-key `secretKeyRef`. Never `envFrom`, never `secrets:` in the
  chart values (ADR-088).

## Health, probes and metrics

- Real health route: `GET /ping` (a DB ping). **There is no `/health`.**
  Probing a missing route returns 404 and liveness restarts the pod.
- `/metrics` is served by a separate listener on `:2112`, so a probe on `:8080`
  cannot see it and a scrape config must target `:2112`.
- Museum's own CORS middleware reflects the request `Origin`. Browser uploads
  still need bucket `cors.json` (`AllowedOrigins`, `Content-MD5` on newer
  builds); that gate is human-owned.

## The two S3 lanes (do not collapse them)

1. **Direct pod→rustfs `:9000`** — ADR-052's `ccnp-rustfs-s3-egress-contract`
   selects namespaces labelled `athanor.io/s3-client: "true"` and pods labelled
   `athanor.io/requires-s3: "true"`. Both are already present for `ente`.
2. **Endpoint path pod→internal gateway `:443`→rustfs `:9000`** — Museum dials
   the *configured endpoint*, so it leaves the app for the gateway VIP. Needs a
   local egress lane (`toFQDNs` matchName + the `ingress` entity on `:443`), and
   the gateway's own upstream hop must have the backend port in
   `ccnp-entity-ingress-gateway-envoy`'s world rule (the cilium#49297
   workaround). Backend ingress already admits `ingress`/`world` on 9000/9001
   via `rustfs-policy`.

A route to a new backend port is a **two-sided** change: check both halves, and
prove the hop with hubble — never claim it from the manifest.

## Android client prerequisites (verified)

Before the 7-tap endpoint step, three things must hold, and a phone browser
returning 200 on `https://ente-api.athanor.local/ping` is the proof of all three:

1. **Tailnet enrolled** through Headscale over the LAN control URL
   (`http://192.168.100.244`; the CF-tunnelled URL strips the TS2021 Upgrade
   header). Enrollment is not access on its own.
2. **Subnet routes accepted**, so the LAN address behind the endpoint is
   reachable off-LAN.
3. **DNS resolves over the tunnel.** Headscale delegates `athanor.local` to
   Blocky (`192.168.100.242`) as split-DNS with `override_local_dns: false`: only
   that domain is queried through the tailnet, device DNS stays primary for
   everything else. Nothing to configure on the phone beyond tailnet DNS.
4. **Athanor Root CA installed as a user certificate.** The internal wildcard is
   issued by the house CA, and this app opts into user CAs —
   `mobile/apps/photos/android/app/src/main/res/xml/network_security_config.xml`
   has `<certificates src="user" />` in its base-config. Most Android apps do
   not, so do not generalize this to the rest of the stack.

A CA rotation (`pki-rotation`) invalidates the phone's copy: reinstall it then.

## Onboarding order (human-gated, ordered)

1. Confirm `ente-db`, `ente-secrets`, `ente-s3`, `ente-backup` are `Ready` and
   the museum pod is `1/1` on `/ping`.
2. `ENTE_INTERNAL_DISABLE_REGISTRATION` stays `"false"` for the signup window.
3. Owner installs Ente Photos on Android, taps the onboarding screen **7 times**,
   enters `https://ente-api.athanor.local`, verifies it from the phone, then
   signs up. The OTP lives in pod logs (no SMTP is configured) and never
   transcribes into git or chat.
4. With `internal.admins` empty, the first account is the admin — that is the
   documented fallback, so the flip below is what closes the window.
5. Flip `ENTE_INTERNAL_DISABLE_REGISTRATION` to `"true"` and re-apply.
6. Owner stores the recovery key in their own KeePass entry. The admin holds no
   copy (R1).

Quotas are CLI-only (`--storage`/`--expires`/`--no-limit`); the CLI cannot
create accounts. Current slice: owner only, 100 GB.

## Restore-drill gate

Not production-ready until a DB PITR point and a matching `athanor-vault`
object generation are proven together: restore the DB in an isolated namespace,
confirm file/collection key rows, confirm the object set at that generation,
then open a client with the owner's master key and decrypt a known photo.
Barman alone is not the gate. The drill needs a named owner and date.

## Defects already fixed — do not reintroduce

1. Route only to the web SPA, with no API route.
2. Probes on `/health` (does not exist) instead of `/ping`.
3. No `s3.<dc>.region` → `MissingRegion` on every object request.
4. `:9000` missing from the gateway world-port lane → gateway routes to the S3
   API drop at the upstream hop.
5. No Museum egress lane to its own endpoint (ADR-052 does not cover the
   gateway hop).
6. Web SPA with no `ENTE_API_ORIGIN`: the image's entrypoint rewrites
   `ENTE_API_ORIGIN_PLACEHOLDER` with `$ENTE_API_ORIGIN`, so unset collapses the
   API base URL to an empty string. The controller itself is gone (defect 7).
7. `random:hex32` for `key_encryption`/`key_hash`: Museum boots, then the first
   signup dies with `invalid key length` (32 hex chars decode to 24 bytes; Ente
   wants base64 of 32). Use `random:b64-32` or write 44-char base64 directly.
8. Trusting "resend code": it posts `/users/ott` without `purpose`, orphaning the
   OTT the signup verification needs (`410 no active OTT`). Resubmit the form.
9. Trusting the client's server setting across restarts: the desktop override is
   lost. `email already registered` = hosted, `User is not registered` 404 =
   ours, a code by email = hosted (no SMTP here).
10. Reading `curl -I /` as an outage: Museum has no `/` route. Health is `/ping`,
   and the probe answers it continuously — check `probe_success{job="ente-api"}`.
11. Browser client adopted under `restricted` while the image needs root: the pod
   never started (`container has runAsNonRoot and image will run as root`). The
   PC client is the desktop app; a browser build is a dependency change.

## Verification commands

```
mise exec -- bash scripts/validate-kustomize.sh apps/ente/base apps/ente/production
mise exec -- bash scripts/validate-kubeconform.sh apps/ente
mise exec -- bash scripts/check-base-integrity.sh --base forgejo/main --all
```

Live proof that the policy actually passes: hubble verdicts on the museum pod
for the `:5432` and `:443` lanes. Local schema checks never prove a CNP.

## Boundaries

- No secret value, key material or recovery key in git, chat or a doc.
- No `apps.*` companion endpoints wired without a decision: public-album
  sharing is explicitly deferred, so it does not work today.
- Route and policy changes follow the house Gates; the CCNP port list is SSOT in
  the policy file, not in ADR prose (ADR-119 amendment 2026-11-25).
