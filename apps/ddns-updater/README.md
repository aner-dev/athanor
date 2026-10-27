# ddns-updater

In-cluster CronJob (every 5m) that keeps `portfolio.athanor.fyi` pointing at
the residential public IP (S7, T1(d)).

How it works: GET egress IP from `https://api.ipify.org` → resolve
`portfolio.athanor.fyi` via cluster DNS → PUT the deSEC rrset
(`/domains/athanor.fyi/rrsets/portfolio/A/`, TTL 3600) **only on drift**.
Logs `ip=<addr> changed=true|false`; the token is never logged.

Notes:

- Image is `python:3.13-alpine` digest-pinned; stdlib (`urllib`/`json`/`socket`)
  is the `curl`+`jq`+`bind-tools` equivalent, so no package install is needed
  at runtime and the CNP egress stays tight.
- Token comes from the `ddns-updater-secrets` ExternalSecret (new namespaced
  record `k8s/ddns-updater/ddns-updater`, property `api_token` — names/refs
  only, never values). BLOCKED until the T1(c) provider-side token rotation:
  the live record does not exist yet, so the secret volume is `optional` and
  drift without a token exits 1 with `error=missing-token` instead of wedging.
- DONE in-branch: adopted in `apps/kustomization.yaml`
  (`./ddns-updater/production/`, passthrough over `base/`) and the
  `k8s/ddns-updater/ddns-updater` entry appended to `secrets/contract.yaml`.
- Remaining human step ONLY: create the live Vault record
  `k8s/ddns-updater/ddns-updater` (property `api_token`) with the rotated
  provider token — exact command is the parent's, not invented here. Until
  then the secret volume stays `optional` and drift exits 1 with
  `error=missing-token` instead of wedging.
