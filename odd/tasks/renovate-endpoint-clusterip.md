# Feature: renovate-endpoint-clusterip

Status: Active — follow-up of renovate-forgejo-ingress (CNP 2b merged as #329).
The CNP opened pod→forgejo:3000, but `RENOVATE_ENDPOINT` still points at the
gateway FQDN whose :443 leg is dead for pods (Envoy epic, separate lane).

## Objective

Point `RENOVATE_ENDPOINT` at the in-cluster ClusterIP over plain HTTP
(`http://forgejo-forgejo-http.forgejo.svc.cluster.local:3000`), the same
shape the runner uses. Unblocks the functional renovate proof → closes R4.

## Specs

- S1 (evidence): debugcurl (renovate ns, CNP label): gateway FQDN:443 →
  `000`/timeout; svc:3000 `/api/v1/version` → HTTP 403-app ("Only signed in
  user is allowed to call APIs") = path open, auth decides. Token proven good
  independently (KeePassXC hash match + API 200s + lengths).
- S2 (change): one value in `apps/renovate/base/cronjob.yaml`, comment records
  the measurement + runner precedent. No TLS in-cluster (same trust domain).
- S3 (not this lane): gateway :443 leg (Envoy epic), snapshot no-route,
  forgejo 500 saga (closed), token scopes (proven).
- S4 (validation): kustomize build + kubeconform; PR CI gates; post-merge
  manual job must Complete.

## Tasks

- [x] T1 Edit `RENOVATE_ENDPOINT` (+ comment).
- [ ] T2 Fast gates + commit (signed) + push + PR (filled body).
- [ ] T3 Merge (human) → manual job Complete → close R4, delete debugcurl.

## Log

- L1 (2026-11-09, user verbatim): "si, abri, pushea y crea PR, todo. fixeemos
  de punta a punta" (covers both lanes of this fix).
- L2: CNP 2b (#329, merged) was necessary but not sufficient; the endpoint
  still aimed at the dead gateway leg.
