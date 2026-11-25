# Librarr integration — books acquisition writer

Scope: `apps/media/librarr/**`, the `media` family overlay, S4/S5 of
`odd/tasks/librarr-books-engine.md`. This is a declarative authorization and
wiring record, not a live attestation and not an endorsement of any source
outside the cluster's provider-admission gate.

## Why a custom sources registry is mandatory

The image resolves its source registry in this order:

1. `LIBRARR_SOURCES_PATH` — a local file;
2. `LIBRARR_SOURCES_URL` — a remote URL;
3. the registry fetched by the image's default URL;
4. a baked-in/offline cache.

PATH takes precedence over all of them. That makes the local ConfigMap at
`/etc/librarr/sources.json` the decisive control: the app never fetches the
upstream default list and never falls back to its cached copy.

This matters because the upstream default registry is a general-purpose
endpoint catalogue. It names direct-source drivers this repository does not
admit, and leaving a switch empty would not remove those drivers — the
registry still declares their endpoints and the binary still registers them.
The only fail-closed shape is a registry containing **no keys for those
drivers at all**. The file authored here therefore has one driver key:
`prowlarr`, with `protocols: ["torznab", "newznab"]` and the in-cluster
Prowlarr Service URL. Unknown JSON keys are ignored by the binary, so the
enforcement is omission plus the PATH override, not a UI setting and not an
environment variable left unset.

Prowlarr itself is a config-plane driver: `PROWLARR_URL` and
`PROWLARR_API_KEY` configure it, not the registry. The API key is a
`secretKeyRef` to the existing ESO-created `prowlarr-secrets` in `media`
(path and property names only in git; no value). qBittorrent is likewise
configured with `QB_URL`, `QB_USER` and `QB_PASS` from the existing
`qbittorrent-secrets`. The search path is consequently:

```text
Librarr ──Torznab/Newznab──> Prowlarr ──enumerated indexers──> trackers
        └──WebUI API v2────> qBittorrent ──shared /data────> media/books
```

No direct-source driver, no site-scrape fallback and no social-catalog CSV
import surface is declared or enabled. The app binary does contain generic
CSV/upload handlers, but this slice exposes no route or policy for them and
adds no file to be imported; the only mounted config is the Prowlarr-only
registry.

## Writer, not reader (ADR-133)

ADR-133 owns the boundary: an acquisition subsystem writes its domain's
library subtree; readers are read-only consumers. Librarr is the
`media/books` writer and mounts the whole `qbittorrent-data` claim at `/data`
with no `subPath`. `IMPORT_MODE=hardlink` keeps the seeded torrent and the
organized book on one filesystem; a `subPath` mount would make `link(2)`
return EXDEV and silently turn imports into full copies.

Librarr is **not** the reader. It has an OPDS catalog and can trigger a Komga
library scan, but the reading surface stays Komga: a future Komga-side scan
trigger would need its own CNP rule pair, and no such lane is opened here.
Readers take RO `subPath` mounts of the shared claim; they never acquire or
organize. Metadata writes inside library objects stay unassigned — this slice
grants no such authority.

## Storage and protection

`/config` is a separate 2Gi `longhorn-strict-local` claim holding
`librarr.db`, the library graph that cannot be reconstructed from the book
files. It is enrolled by intent in a per-app Longhorn `librarr` group
(daily local snapshot retain 7, weekly S3 backup retain 4) following the
chaptarr precedent. The imperative Volume label is still required before any
job fires; the PVC label alone is not coverage. Book bytes live on
`qbittorrent-data` and belong to that claim's backup lane.

## Exposure and network

One HTTPRoute attaches to `internal-gateway` only (`librarr.athanor.local`);
there is no external parentRef, no load balancer and no Authelia filter. The
CNP selects `app.kubernetes.io/name=librarr`, admits the gateway `ingress`
entity and the `media` family on 5050, and permits egress only to Prowlarr
`:9696` and qBittorrent `:8080`. DNS is inherited from
`ccnp-global-dns-egress`; no per-workload `:53`, world, FQDN or metrics lane
exists. Tracker traffic is Prowlarr's responsibility.

Both reciprocal items are wired in this slice: the `librarr` ingress lane in
qBittorrent's enumerated CNP (port `8080`, namespace-prefixed selector) and
the Blocky `customDNS` entry for `librarr.athanor.local`. CNP preflight and
live DNS resolution remain post-merge attestations.

## Evidence and limits

- Image tag and OCI index digest were read from the public registry at
  authoring time (`crane ls`, `crane digest`); image config and OpenAPI
  strings were inspected for the port, uid, env keys and unauthenticated
  health route. None of that is live-cluster state.
- Local evidence is in `odd/librarr-books-engine/testing-plan.md`:
  kustomize base/production/family builds, scoped kubeconform, schema check
  of the app-template values, `git diff --check` and a hidden-aware banned-
  literal grep over the authored files.
- Not proven here: ESO sync state, Flux reconciliation, route DNS, CNP
  datapath verdicts, a real grab/import, hardlink behavior in the running
  pod, and Longhorn job firing. Those are post-merge attestations, not
  implied by a green local gate.
