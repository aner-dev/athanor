# CI Runner Images — SSOT

**Status:** doctrine. **Decided:** 2026-10-11/12 (CI red investigation + image review).
**Scope:** every engine image available to Forgejo Actions jobs in
`forgejo.athanor.local/athanor/ci/*`, as mapped in
`apps/forgejo-runner/base/helm-release.yaml` (`runner.labels`).

Agents scheduling CI work read THIS file, not the individual guides. Each image
below follows the same schema: status, necessity, limitations, boundaries, in-repo
use cases. The selection rule is one line:

> **`debian-slim` by default. `ubuntu-*` last resort. `alpine`/`wolfi` only for
> sh-only + static-binary jobs. `gpu` nonexistent until hardware lands.**
> (RHEL/ubi9 was removed 2026-10-12: no consumer, no label, no foreseeable need —
> re-seed on a real RHEL job, not before.)

## Master table

| Label | Local image | Upstream base | Status | Role |
|---|---|---|---|---|
| `ubuntu-latest`, `ubuntu-noble` | `athanor/ci/ubuntu-runner` | `docker.io/library/ubuntu:noble` | Base only (no CI toolchain) | Last-resort fallback: rebuild the engine before scheduling anything on it |
| `debian-slim` | `athanor/ci/debian-runner` | `docker.io/library/debian:bookworm-slim` | Engine (default) | All bash/toolchain gates (`pr-gate`, `openbao-ci`, `publish-crds`) |
| `alpine-latest` | `athanor/ci/alpine-runner` | `docker.io/library/alpine:latest` | Restricted | sh-only + static binaries (see §Alpine) |
| `wolfi-base` | `athanor/ci/wolfi-base` | `cgr.dev/chainguard/wolfi-base` | Restricted | Minimal + **glibc** jobs without bash (see §Wolfi) |
| `gpu-latest` | `athanor/ci/gpu-runner@<digest>` | — | Placeholder (unusable) | Reserved for future GPU node |

`ubuntu-latest` and `ubuntu-noble` currently resolve to the SAME digest
(`sha256:40855cec…`); two labels, one image. The `gpu-latest` digest is a
literal `<digest>` placeholder — any job scheduled on it fails.

Verify, don't trust: `-runner` images are the upstream base plus the tooling
we bake. `debian-slim` is built from `apps/forgejo-runner/Containerfile`; the
other three are the bare upstream bases (no node, no mise, no bash on Alpine).
After pulling, confirm content with `podman image inspect` — never assume
`node`, `bash`, or `mise` is present (the 2026-10-10/11 CI outage was exactly
that assumption: no `node` for `actions/checkout@v4`, every job dead in ~4s;
see `odd/tasks/ci-image-node.md`).

---

## Actions resolve locally — this pod has no internet egress

`uses:` fetches action **source code**, not an image. The runner daemon clones
`<DEFAULT_ACTIONS_URL>/<owner>/<repo>` **before** the job container runs a single
step, so a dead base URL kills the job while the container itself started fine.

This pod cannot reach the public internet. Measured 2026-10-21 by packet capture:
the pod's egress **leaves without masquerade**, so the peer answers ICMP
unreachable for an unroutable `10.42.x.x` source and the socket fails at once.
An earlier reading — "node-level drop, below Cilium policy" — was measured and is
**false**; do not repeat it. Either way the conclusion holds: no policy rule
makes this pod reach the internet, so actions must resolve in-cluster.

Consequences:

- `apps/forgejo/base/helm-release.yaml` points `[actions] DEFAULT_ACTIONS_URL` at
  this instance, so a short-form `uses:` resolves in-cluster.
- The action is **vendored inside this repository** at `.forgejo/actions/checkout`
  and referenced as
  `uses: forgejo_admin/athanor/.forgejo/actions/checkout@main`. The ref is the
  branch, never the PR head, so a PR cannot widen its own gate by editing the
  action it runs — same principle as the branch vocabulary.

### Why the action must live in THIS repository

`act` authenticates the action clone with its own URL-scoped
`http.<instance>/.extraHeader`, carrying the **job token**. That token is scoped to
whichever repository the job is building, and a URL-scoped header overrides any
credential helper, `.netrc` or PAT — so an action living in a *different*
repository cannot be cloned on this instance, and no amount of local credentials
changes that. The failure is explicit once the log level is `debug`:

```text
git --no-replace-objects --config-env http.https://<host>/.extraHeader=GIT_AUTH_HEADER ls-remote -- …/actions/checkout HEAD
  remote: User permission denied
  fatal: unable to access '…/actions/checkout/': The requested URL returned error: 403
```

Pointing `DEFAULT_ACTIONS_URL` at a *different* host would dodge the header, but
then resolution depends on whatever lane serves that host — not a property worth
inheriting. Keeping the action inside `forgejo_admin/athanor` makes the clone a
clone of the repo the job token is valid for, and leaves exactly one transport to
configure.

### The one transport the daemon needs

The clone is done by the `git` **binary**, which is not Go and therefore ignores
`SSL_CERT_FILE` and `REQUESTS_CA_BUNDLE`:

| Requirement | Why | Where it is configured |
| --- | --- | --- |
| `GIT_SSL_CAINFO` → trust-manager bundle | the daemon's own clone of the vendored action runs inside the runner pod (not a job container): `git` only trusts a CA it is told about, otherwise "unable to get local issuer certificate (20)" | runner HelmRelease `args` prologue |
| Internal root CA in the **image** trust store | the job container runs on host podman and cannot see the pod's bundle; without it every `git`/`curl` inside the job fails with error 60 | `apps/forgejo-runner/Containerfile` (BuildKit secret `internal_root_ca`) |

No credential belongs in the runner: the job token already is the credential.

### The address must be one job containers can resolve

The runner's `--url` is **two things at once**: the daemon's endpoint and the
server URL `act` advertises to job containers (they build the clone URL from it).
One knob, two consumers with *different* resolvers:

| Consumer | Resolver | Resolves `*.svc.cluster.local` | Resolves `forgejo.athanor.local` |
| --- | --- | --- | --- |
| runner pod (daemon, gRPC + workflow fetch) | CoreDNS | yes | yes (forwarded to Blocky) |
| job container (checkout) | `container.options --dns=<Blocky>` via pasta | **no — NXDOMAIN** | yes |

So both addresses in the repo are the internal-zone name and never the ClusterIP
Service FQDN: `--url` in `apps/forgejo-runner/base/helm-release.yaml` and
`[actions] DEFAULT_ACTIONS_URL` in `apps/forgejo/base/helm-release.yaml`. The
measured failure when they drift apart is flat and easy to misread as a CA or
token problem:

```text
fatal: unable to access 'https://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/…/athanor/':
  Could not resolve host: forgejo-forgejo-http.forgejo.svc.cluster.local
```

The `:9443` lane is TLS **passthrough**: `openssl s_client -alpn h2` reports
`ALPN protocol: h2` and a verifying chain, so the daemon's gRPC `Declare` keeps a
direct path to Forgejo. It is NOT the Envoy L7 listener that answers 403.

### Reading a job log without touching the cluster

This Forgejo build exposes no `/actions/runs/{id}/jobs` endpoint (404), so
`gt run view|logs` cannot show a job (S3, `gitea/cli#53` — `tea actions runs`
failed the same way). The log is stored compressed on
disk in the Forgejo pod, next to the task id the daemon prints
(`received task 893 of job branch-name`):

```sh
kubectl -n forgejo exec <forgejo-pod> -c forgejo -- \
  sh -c 'find /data/actions_log/<owner>/<repo> -name "893.log.zst"'
kubectl -n forgejo exec <forgejo-pod> -c forgejo -- \
  sh -c 'cat /data/actions_log/<owner>/<repo>/7d/893.log.zst' | zstd -d
```

Prefer this over raising `log.level: debug`: it costs no drift and cannot filter
away the step output. `grep '^\[PR Gate'`-style filters are how a red run was once
read as green.

**Symptom:** the job fails at "Checkout" and the run is worthless — but read the
step log first (see "Reading a job log without touching the cluster" above), and
only raise `log.level: debug` when the stored log is genuinely missing. A live
ConfigMap patch does **not** reach a running pod: `subPath` mounts never update
and the Helm checksum only changes on a render, so a `flux reconcile … --force`
plus an explicit `kubectl rollout restart` are both required — and verify by
grepping the mounted file *inside* the pod, never the ConfigMap. Reconciling the
source and the HelmRelease is not enough either: the Kustomization is what carries
the manifest, and `layer-05-apps` will simply sit blocked while its dependency is
not ready.

### Updating the vendored action

```sh
git clone --mirror https://github.com/actions/checkout /tmp/acm.git
git -C /tmp/acm.git archive <tag-or-sha> action.yml dist LICENSE \
  | tar -x -C .forgejo/actions/checkout/
```

Record the upstream ref in the comment on each `uses:` line and never hand-edit
`dist/` — it is the action's own bundle.

---

## debian-slim — the default engine

**Upstream:** `docker.io/library/debian:bookworm-slim` (~80 MB). **Libc:** glibc.
**Shell:** bash. **PM:** apt.

**Functional necessity.** The pragmatic middle the whole gate stack was designed
for, whether by accident or luck: every script in `scripts/` (`#!/bin/bash`,
arrays, `pipefail`, process substitution), `actions/checkout@v4` (needs Node 20),
`validate-yaml.sh` (needs python3), and the mise toolchain (several pinned tools
ship glibc builds) run here with zero friction. Industry consensus backs this as
the default container base: small, stable, conservatively maintained
(https://scanrook.io/blog/ubuntu-vs-debian-docker-base-image,
https://dockerbuild.com/tutorials/choosing-a-base-image).

**Limitations.** ~80 MB pull (vs ~5 MB Alpine) — irrelevant on a warm single node.
`bookworm-slim` strips docs/man pages; package versions are stable, not fresh
(if a gate ever needs a newer-than-stable package, that is the trigger to look at
Ubuntu, not before). No `node`/`mise` until baked into OUR image build.

**Boundaries.** MUST: all `pr-gate.yaml` jobs, `openbao-ci.yaml`, `publish-crds.yaml`,
any job running `scripts/*`, checkout, mise, Node, or Python. MUST NOT: nothing
currently — if a job fits Alpine/Wolfi's narrow box below, it MAY move there, but
never MUST.

**Baked content (2026-10-19 rebuild):** bash, git, curl, python3, gawk, Node
20.20.2, mise 2026.10.8, the mise-managed Python 3.13.16 and the gate toolchain
(kustomize, kubeconform, yamllint, kube-linter, yq, jq, yayamlls). Jobs then run
`mise trust && mise install --locked` and execute gates via `mise exec`. Pins in
`mise.toml`/`mise.lock` become law and the per-job `curl`-from-github Setup steps
get deleted.

**Internal root CA (required).** Jobs run on the HOST's podman, outside the
cluster, so the trust-manager bundle mounted into the runner pod
(`/etc/trust-manager/bundles/athanor-homelab-root-ca/ca.crt`) is **not visible to
a job container** and cannot be bind-mounted into one: podman resolves a bind
source on the host, where that path does not exist (`statfs …: no such file or
directory`). The CA therefore lives in the image trust store:
`/usr/local/share/ca-certificates/athanor-homelab-root-ca.crt` + `update-ca-certificates`,
which is the default bundle for OpenSSL (`curl`, `python3`) **and** git's libcurl.
Inside a job no `GIT_SSL_CAINFO`/`SSL_CERT_FILE` is needed for TLS to verify.
The PEM is **not in this repo**: the build takes it as a BuildKit secret
(`--secret id=internal_root_ca`) sourced from the live Secret
`athanor-homelab-root-ca-bundle`; the build fails if the secret is missing.

Three engine details are load-bearing — each one paid for with a failed CI run:

- **`gawk`, not mawk.** The repo scripts use interval expressions (`{1,6}`) that
  mawk does not implement. With mawk, `check-adr.sh` reported false failures on
  three ADRs that pass on the workstation.
- **A mise-managed `python`.** The pypi backend resolves its dependency graph
  with an interpreter; without one, `mise install --locked yamllint` aborts and
  every job that touches the toolchain dies.
- **`MISE_AUTO_INSTALL=false`.** `mise exec` must not resolve the repo's whole
  tool list (dev-only tools included) inside a job — that is the "~100
  downloads per job" antipattern the workflow standard forbids.

---

## Rebuilding and re-pinning (the procedure)

The engine image is built from `apps/forgejo-runner/Containerfile` and pinned by
digest in `apps/forgejo-runner/base/helm-release.yaml` (`runner.labels`).
Rebuilds are deliberate and open a PR that re-pins.

```bash
# from the repo root — per container-build-standard: --reproducible + OCI
# source/revision labels (same fields oci-artifact-standard uses).
# The internal root CA is a required build input: export it from the live
# Secret into a temp file (key name only, never printed) and pass it as a
# BuildKit secret. There is no default and nothing is committed.
kubectl get secret athanor-homelab-root-ca-bundle -n forgejo-runner \
  -o go-template='{{index .data "ca.crt" | base64decode}}' \
  > "${TMPDIR:-/tmp}/athanor-root-ca.crt"
podman build --format oci --reproducible \
  --secret id=internal_root_ca,src="${TMPDIR:-/tmp}/athanor-root-ca.crt" \
  --label org.opencontainers.image.source="forgejo.athanor.local:9443/forgejo_admin/athanor" \
  --label org.opencontainers.image.revision="$(git rev-parse HEAD)" \
  -t forgejo.athanor.local:9443/athanor/ci/debian-runner:bookworm-slim \
  apps/forgejo-runner
podman push --format oci forgejo.athanor.local:9443/athanor/ci/debian-runner:bookworm-slim
```

Rules the 2026-10-19 outage taught (`odd/tasks/ci-image-node.md`):

- **Never transcribe a digest by hand.** Read the tag's `Docker-Content-Digest`
  from the registry and validate it against `^sha256:[0-9a-f]{64}$` before
  pinning. A hand-copied digest lost three characters and produced a false
  "image missing" verdict.
- **A digest that 404s is a dead pin, not a broken registry.** Check the
  registry catalog (`/v2/_catalog`) before assuming the image was never
  pushed: on 2026-10-19 the pinned digests were gone while the tags still
  pointed at older builds.
- **Verify the pull, not the manifest.** `podman pull` the exact
  `repo@sha256:<digest>` reference and run the gate scripts inside it. The
  engine contract is: `mise install --locked <list>` succeeds and
  `mise exec -- bash scripts/<gate>.sh` reproduces the workstation result.
- **Push destination.** The canonical registry is `registry.athanor.local`
  (see the `forgejo-registry` skill). While the gateway L7 is down (403),
  `forgejo.athanor.local:9443` serves the SAME backing store and is the
  hostname the runner pulls from — digests are the identity, so the artifact
  lands in the same place. The canonical URL serves it once the gateway heals.
- **A cached layer can serve the OLD CA.** podman's layer cache does not key on
  the BuildKit secret, so a rebuild with a rotated bundle reuses the cached
  `install`/`update-ca-certificates` layer and the image keeps the retired CA.
  After any CA change build with `--no-cache` and re-verify trust by effect.
- **A CA rotation is an image rebuild, not a reconcile.** trust-manager updates
  the bundle Secret and the runner pod picks it up, but job containers keep the
  CA baked into the image. If nobody rebuilds + re-pins the digest, jobs fail at
  checkout with `unable to get local issuer certificate (60)` while the runner
  pod looks healthy — that asymmetry is the tell. After any CA change, rebuild and
  prove trust by effect: no `-k`, HTTP status must be 200/401/403.
- **The runner reads its config from a `subPath` mount.** app-template computes
  `checksum/configMaps` (3.7.3 and ≥5.x alike), so a ConfigMap data change rolls
  the Deployment automatically. Verify with
  `kubectl rollout status deploy/forgejo-runner -n forgejo-runner`; keep the
  manual `rollout restart` only as an explicit fallback.

---

## ubuntu-runner — last resort

**Upstream:** `docker.io/library/ubuntu:noble` (~190 MB). **Libc:** glibc.
**Shell:** bash. **PM:** apt.

**Functional necessity.** Two things only: (1) GitHub-compat — tutorials, third-party
actions, and install scripts target Ubuntu first, so when something "just works on
GitHub-hosted runners" and you need to reproduce it, this is the image; (2) package
breadth/freshness — noble's apt carries newer packages and PPAs that bookworm lacks.
It is a fallback, not a platform.

**Limitations.** More than double the weight of `debian-slim` for the same glibc +
bash + apt fundamentals — every job pays pull/startup overhead on a node shared
with all workloads. Larger package set = larger CVE surface to triage. Same
missing-toolchain caveat as Debian: OUR build must add node/mise; upstream noble
does not ship them.

**Boundaries.** MUST: only jobs that demonstrably fail on `debian-slim` (missing
package version, GitHub-action compat) with the failure recorded. MUST NOT: default
scheduling — `runs-on: ubuntu-latest` on a job that runs fine on Debian is a
scheduling bug, not a preference. No NEW job may default to Ubuntu without the
debian-failure evidence.

**Use cases in this repo.** Documented fallback only. The published
`ubuntu-runner` image is the bare upstream base (no node/mise): the Debian
engine landed 2026-10-19 and `pr-gate.yaml` runs on `debian-slim`. Rebuild the
Ubuntu engine (same recipe, `ubuntu:noble` base) before scheduling anything on
`ubuntu-latest`.

---

## alpine-runner — restricted

**Upstream:** `docker.io/library/alpine:latest` (~5 MB). **Libc:** musl.
**Shell:** BusyBox `ash` (no bash). **PM:** apk.

**Functional necessity.** Tiny pull, minimal attack surface, `sh` + `apk` for glue,
and static binaries (Go/Rust, kubectl, flux) run fine. The upstream-recommended
pattern (Docker Official Image docs): minimal base for utilities and statically
shipped apps. Full rationale, kept current: this section absorbs the former
`alpine-image-scope.md` (deleted 2026-10-12 to keep this file the single source).

**Premise correction.** Alpine CAN run bash (`apk add bash`). The constraint is
economic: bash + git + curl + Node + python3 + glibc-compat on Alpine is a slower,
stranger Debian. If the job needs that stack, schedule `debian-slim` from the start.

**Limitations (verified).**
1. No bash/glibc by default — `scripts/*` (arrays, `pipefail`) die under `ash`.
   (https://stackoverflow.com/questions/44803982)
2. glibc binaries die on musl — `actions/checkout@v4`'s Node fails with
   `no such file or directory` (the missing file is the glibc loader); same class
   in `actions/setup-node` on Alpine. Moving gates to Alpine would NOT fix the 4s
   checkout death, only change its error string.
   (https://github.com/actions/runner/issues/3852,
   https://github.com/actions/setup-node/issues/1293)
3. Python C-extension wheels are second-class on musl (source builds or failures).
4. musl DNS ignores `search`/`domain` in resolv.conf
   (https://github.com/gliderlabs/docker-alpine/blob/master/docs/caveats.md) —
   short-name dialing (`forgejo`, `*.svc.cluster.local` via search domains) must be
   re-verified with FQDNs or failures masquerade as network-policy bugs.
5. Scanner CVE false positives (glibc-mapped DBs); proprietary agents often glibc-only.
   (https://khimananda.com/blog/choosing-a-base-image-alpine-vs-debian-vs-distroless)

**Boundaries.** MUST: POSIX-sh-only, static binaries, smoke tests, FQDN-only
networking. MUST NOT: any `#!/bin/bash` script, checkout/Node steps, Python/pip,
mise toolchain, search-domain-dependent dialing.

**Use cases in this repo.** `tests/storage/longhorn-smoke-test.yaml` (already correct).
Explicitly out: `pr-gate`, `openbao-ci`, `publish-crds` — forever, by doctrine, not by taste.

---

## wolfi-base — restricted (the glibc minimal)

**Upstream:** `cgr.dev/chainguard/wolfi-base`. **Libc:** glibc — Wolfi deliberately
chose glibc over musl (https://edu.chainguard.dev/chainguard/containers/concepts/glibc-vs-musl).
**Shell:** BusyBox `ash` (no bash). **PM:** apk.

**Functional necessity.** The correction to our old "(musl, tiny)" grouping: Wolfi is
minimal like Alpine but WITHOUT the musl tax — glibc-linked binaries (Node, mise
tools, compiled toolchains) actually execute. It is the right "tiny" when the job
needs a real libc but no shell beyond `sh` and no package breadth.

**Limitations.** Still ash-only (bash gates stay out). Still minimal (no git/node/python
until added). Wolfi is a young distro: package names/availability differ from apt,
tutorials assume Debian, and `apk` on Wolfi tracks Chainguard's repos — availability
of any given package must be checked, not assumed. Supply-chain upside (clean SBOM,
signed packages) matters for shipped apps more than for ephemeral CI engines.

**Boundaries.** MUST: minimal jobs needing glibc binaries but only `sh`
(e.g. running a prebuilt static-ish toolchain entrypoint, version probes with
glibc-linked tools). MUST NOT: bash gates, checkout steps (needs Node 20 in OUR
build anyway — and if you are baking Node, bake it into Debian), Python, mise.

**Use cases in this repo.** None scheduled today. Candidate for future tiny-glibc jobs;
until one exists it stays registered-but-unused. If after six months nothing uses it,
revisit removal — an unused label is harmless, but honesty in this table matters more.

---

## gpu-runner — placeholder

No image, no digest, no hardware. The `gpu-latest` label exists so the future slot has
a name (`athanor-runner-gpu-01` per `docs/conventions/forgejo-runner-naming.md`), and
the roadmap (runner README: NVIDIA runtime swap, compound `runs-on` labels) is real
but gated on a second node — the current box has no GPU headroom (see
`docs/conventions/hardware-limits.md`). Nothing to document beyond this: any job
scheduled on `gpu-latest` today fails. Tracked in `odd/tasks/forgejo-runner-enhancements.md`.

---

## Gap analysis — do we need another image? (2026-10-12)

**Short answer: no.** The stack covers every axis a single-node homelab CI needs:

| Need | Covered by |
|---|---|
| Default glibc+bash+apt gates | `debian-slim` |
| Newer packages / GitHub-compat fallback | `ubuntu-runner` |
| Tiny sh-only + static binaries | `alpine-runner` |
| Tiny + real glibc, no bash | `wolfi-base` |
| GPU workloads | Nothing — correctly so (no hardware) |

Images deliberately NOT added: **distroless/scratch** (no shell — unusable as an act
engine, which must execute run steps), **a dedicated "node:20" image** (Node is
toolchain, not a base — it gets baked into the Debian build, not seated beside it),
**a second Ubuntu variant** (`ubuntu-noble` already duplicates `ubuntu-latest`'s
digest — collapse, don't expand), **a GPU image** (build it when the node exists;
a CUDA base pulled to a box without NVIDIA runtime is dead weight).

**Open actions, not new images:** (1) bake node 20 + mise + bash/git/python3 into
`debian-runner` and flip `pr-gate` to it; (2) materialize `gpu-runner` only with the
hardware project. Revisit this section when either lands.

## References

- Seeded-images table: [Seeded OCI Runner Images](forgejo-container-registry-images.md)
- Runner registration + labels: [apps/forgejo-runner/README](../../apps/forgejo-runner/README.md)
- Labels map: `apps/forgejo-runner/base/helm-release.yaml` (`runner.labels`)
- Naming: [forgejo-runner-naming](../conventions/forgejo-runner-naming.md)
- Sizing math: [hardware-limits](../conventions/hardware-limits.md)
- Root-caused checkout death: `odd/tasks/ci-image-node.md`
