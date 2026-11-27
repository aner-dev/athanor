---
name: desec-io
description: >
  Trigger: desec, deSEC, dedyn, DNS API token, token management, perm_manage_tokens,
  rrsets, ddns-updater, cert-manager DNS-01. Operate the deSEC DNS API from CLI
  without the web UI: read-only probes, scoped-token ceremony, and rotation.
  Credential comes from OpenBao host plane, never from chat, argv, or logs.
license: Apache-2.0
metadata:
  author: aner
  version: "0.1.0"
  status: experimental
  tags: "desec,dns,tokens,rrsets,ddns,cert-manager,openbao"
  adr: ""
---

# deSEC IO

deSEC (`https://desec.io/api/v1`) is fully API-driven: tokens and DNS records
need no web UI. The one human act is minting the **managing token** (with
`perm_manage_tokens`) once via the UI — the API cannot bootstrap manage
permission (chicken-and-egg: creating a managing token requires one).

## Credential

- Record `secret/data/host/agent/desec`, property `desec_management_token`
  (host plane, seeded with `scripts/host-seed.sh`; workload tokens stay in
  `k8s/*` records via the contract, never here).
- Read names only: `bao read -format=json secret/data/host/agent/desec` shows
  NAMES only (`jq -r '.data.data | keys'`). Values travel in shell vars into
  a `curl` header and are never printed, logged, or pasted into chat.
- Workload tokens (`k8s/cert-manager/desec`, `k8s/ddns-updater/ddns-updater`)
  are scoped (policies per domain/subname/type) with `perm_manage_tokens: false`.

## Read-only probes (safe anytime)

```sh
T="$(bao read -format=json secret/data/host/agent/desec | jq -jr .data.data.desec_management_token)"
curl -s -H "Authorization: Token $T" https://desec.io/api/v1/auth/tokens/ \
  | jq -r '.[] | "\(.name // "?") last=\(.last_used)"'
unset T
```

- `200` with a token list = managing token alive. `403 permission_denied` =
  token scoped without manage (expected for workload tokens, not proof dead).
- Token list responses never contain secret values: names/ids/permissions
  metadata is safe to show.

## Scoped-token ceremony (new workload token)

1. Human confirms the policy (domain, subname, type, `perm_write` only).
2. `POST /api/v1/auth/tokens/` with `{"name": ..., "permissions": ...,
   "policies": [...]}` authenticated by the managing token. The secret value
   is shown ONCE: pipe it straight into the seed stdin mold, never display it.
3. Seed the workload record (`host:seed` for host plane, `bao:converge
   --rotate-external` for `k8s/*` with its contract entry), `force-sync` the
   ExternalSecret, verify by effect (ESO `Ready`, a DNS write succeeds).

## Rotation

- Compromise/leak of a workload token: revoke at provider
  (`DELETE /auth/tokens/{id}/`), then provider ceremony + resync (§A of the
  rotation decision tree). Never just overwrite locally.
- Managing token: human-gated rotation only; record the event in the
  feature/odd Log (metadata only).

## Never

- `curl -H "Authorization: Token <literal>"` (value in argv/history).
- Paste a token value into chat, transcripts, issues, or docs.
- `perm_manage_tokens: true` on workload tokens.
- Confuse 403-on-manage with a dead token: check ESO sync for liveness.
