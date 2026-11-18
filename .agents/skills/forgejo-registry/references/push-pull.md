# Push / Pull Recipes (Forgejo registry)

Conventions: `{registry}/athanor/<name>`, short-SHA + `latest` tags, digest
pins for consumers ([oci-artifact-standard](../../../../docs/conventions/oci-artifact-standard.md)).
Never print credentials. `REGISTRY_TOKEN` arrives via env, never argv history
(`read -s`, never `echo`).

## Container images (podman, CI or workstation)

```bash
# Login once per session — note --authfile (podman default authfile is NOT
# ~/.docker/config.json, which is what flux/ORAS read)
podman login registry.athanor.local \
  --username "$REGISTRY_USER" \
  --authfile ~/.docker/config.json \
  --password-stdin <<< "$REGISTRY_TOKEN"

# Push (tags already applied at build: short-SHA + latest)
podman push registry.athanor.local/athanor/ci/<image>:<sha>
podman push registry.athanor.local/athanor/ci/<image>:latest

# Pull + verify digest
podman pull registry.athanor.local/athanor/ci/<image>:<sha>
```

## Flux OCI artifacts (flux CLI via mise, no install)

```bash
mise x flux2 -- flux push artifact "oci://registry.athanor.local/athanor/<name>:$(git rev-parse --short HEAD)" \
  --path=./path/to/manifests \
  --source="$(git config --get remote.origin.url)" \
  --revision="main@sha1:$(git rev-parse HEAD)" \
  --reproducible \
  --creds "$REGISTRY_USER:$REGISTRY_TOKEN" \
  -o yaml   # capture the digest for the consumer pin
```

## Workstation ceremony (gateway healthy)

Same as CI but `podman login` interactive once, then push/pull as above
against `registry.athanor.local`. Refresh system trust after CA rotations:
`mise run refresh-ca`.

## Workstation ceremony (gateway L7 down)

1. `localhost:3000` port-forward reaches Forgejo directly — but ONLY the
   front door (the token challenge uses the advertised ROOT_URL hostname).
2. For reads/UI checks (`tea`, Packages tab), `localhost:3000` suffices.
3. For pushes, add the tunnel: `127.0.0.1 forgejo.athanor.local
   registry.athanor.local` in `/etc/hosts` (sudo) + `sudo kubectl
   port-forward -n forgejo svc/<same-svc-as-working-forward> 443:3000`,
   then push against the canonical https URL (cert validates via Athanor CA;
   `--insecure-registry` fallback if it protests).
4. **Mandatory cleanup:** remove the hosts lines and stop the forward —
   a stale override shadows real DNS after the gateway heals and produces
   ghost failures.

## Verify in UI

`https://<working-host>/athanor/-/packages` (or `localhost:3000` equivalent):
package `athanor/<name>` shows both tags. Record the digest from push output
into the ODD tracker — it becomes the consumer pin.

## Inspect (read-only; needs registry auth, never prints secrets)

```bash
# Tag discovery + digest reads (crane first choice)
crane ls registry.athanor.local/athanor/<name>
crane digest registry.athanor.local/athanor/<name>:<tag>

# Manifest-level inspection (oras; same authfile the skill mandates)
REGISTRY_AUTH_FILE=~/.docker/config.json mise exec -- oras manifest fetch \
  registry.athanor.local/athanor/<name>@sha256:<digest>
```

## Verify against the registry (trial-gated: wire after T2/T3 go green)

- `cosign verify --key <repo-pubkey> registry.athanor.local/athanor/<name>@sha256:<digest>`
  (T2: key material is repo-scope Actions secrets; pubkey lives in docs, never the private key).
- `trivy image registry.athanor.local/athanor/<name>:<sha>` (T3: same scanner,
  registry target instead of the assembled rootfs).
Until the trials prove green these stay SIGNAL-only in CI — not agent recipes yet.
