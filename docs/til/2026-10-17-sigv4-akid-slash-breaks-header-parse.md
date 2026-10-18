# TIL: a `/` in the S3 access key ID breaks the SigV4 header parse (400, not 403)

Date: 2026-10-17. Found while closing T3 of `fix/8000-egress-deny`
(`forgejo-db` barman exit 4, `ContinuousArchiving=False`).

## What you see

Client side (CNPG barman / any S3 SDK):

```text
HeadBucket 400 Bad Request  ->  barman-cloud-check-wal-archive exit 4
```

Server side (RustFS logs):

```json
{"level":"ERROR","fields":{"error":"S3Error { code: InvalidRequest,
 message: \"invalid header: authorization\", source: ParseAuthorizationError { .. } .. }"},
 "target":"s3s::ops"}
```

100% of requests fail this way, at every retry, forever.

## Why it happens (verified, not guessed)

AWS Signature Version 4 embeds the access key ID inside the slash-delimited
credential scope of the `Authorization` header:

```text
AWS4-HMAC-SHA256 Credential=<AKID>/<date>/<region>/s3/aws4_request, SignedHeaders=..., Signature=...
```

With a `/` inside `<AKID>` the scope no longer splits into the expected five
segments, so the header is rejected **at parse time, before any credential
lookup**. Consequences:

- The status is `400 InvalidRequest`, never `403` — permissions were never
  consulted, so looking at policies/buckets/endpoints is wasted effort.
- The secret key is irrelevant: it never travels in the request, it only
  derives the HMAC locally. Free to contain `/`, `+`, `=`.
- Upstream: RustFS docs "Credential Management" ("Do not include `/` in
  `RUSTFS_ACCESS_KEY` … recommend `A-Z0-9`; do not use unmodified Base64") and
  rustfs/rustfs#3959 (maintainer answer; a docs issue — the behaviour is
  documented, not patched, so the guardrail is caller-side).

## Dead ends worth not repeating

- **Whitespace hypothesis first.** It looked like a trailing newline in the
  OpenBao entry. `xxd` on the decoded values showed clean bytes (`00`/`010`
  dump, no `0a`/`20`) — hypothesis dead, and it had already produced a wrong
  fix direction (rewrite the secret values).
- **Bucket / endpoint hunting.** The bucket existed (`rustfs-bucket-bootstrap`)
  and the path was policy-clean (zero `:9000` drops in hubble), so neither
  could explain a parse error.

## How to confirm without reading the value

The charset is the only thing that matters, and it is not a secret:

```bash
kubectl get secret <app>-backup-secret -n <ns> -o jsonpath='{.data.S3_ACCESS_KEY}' \
  | base64 -d | grep -q '/' && echo "AKID-CON-SLASH-ROTO" || echo "akid-sin-slash"
```

An SHA-256 prefix is enough to compare key material across secrets without
printing it, e.g. to prove that an app's keys differ from the cluster master:

```bash
kubectl get secret <s> -n <ns> -o jsonpath='{.data.<k>}' | base64 -d | sha256sum | cut -c1-16
```

Dictionary-word guess check on a hash (again, nothing printed that is secret):
`echo -n admin | sha256sum` matching the observed prefix tells you the AKID is
a guessable word — which is how the live RustFS master AKID was found to be
literally `admin`.

## Action

- AKID charset: `A-Z0-9` only. Mint with `tr -dc 'A-Z0-9' </dev/urandom`, or let
  RustFS generate it. Never `openssl rand -base64` for the AKID.
- Keep full entropy in the secret key; `/` there is fine.
- Rule lives in `docs/conventions/rustfs-ops.md` § Credential Charset. No repo
  CI gate can enforce it, because validating a key means reading a secret value,
  which this repo forbids — enforcement belongs in the minting recipe.
