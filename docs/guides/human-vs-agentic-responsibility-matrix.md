# Human vs Agentic Responsibility Matrix

Generalises the split already proven by the GitHub credentials runbook
(C1 human / C1a agent / C2 machine / C3 poller — see
[github-credentials-runbook](github-credentials-runbook.md)): one class,
one scope set, one home. The same three questions apply to every secret
class below: **who mints, who holds, who rotates.**

## The rule behind the table

- **Humans do ceremonies** (create the account at the provider, paste once,
  approve). **Agents do plumbing** (seed a host-plane record, mint a scoped
  token from an existing admin credential, converge, annotate, verify by
  effect) — under explicit per-operation authorisation, never ambiently, and
  only where ADR-111 allows it. An agent acknowledgement per minted credential
  is a recorded decision, not a control.
- The keyring holds one credential per (host, account): the agent credential
  never goes in the keyring (it would overwrite the human's).
- Material lives in OpenBao (workload/host plane) or in the Flux/SOPS lane
  (alerting path). Git holds shape only. Values never enter transcripts:
  a pasted value is a rotation event, not a typo.

## Matrix

| Class | Examples | Mints | Holds | Rotates | Agent may… |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Human interactive** (C1) | `gh` daily-use PAT (`repo`+`read:org`) | human in provider UI | OS keyring (human profile) + OpenBao copy for tooling | human every 90d / on suspicion (one mint, two writes, revoke old) | verify by effect only (`gh auth status`, `api user`); never read the token |
| **Agent-scoped** (C1a) | issue-filer PAT (narrowest scope that works) | human in provider UI | OpenBao → env (`GH_TOKEN`); never keyring/git/SOPS | human ceremony, agent confirms acting account | use via harness (`--credential c1a`); never persist it |
| **Machine** (C2) | GitHub App installation token / fine-grained PAT | human creates App, key in OpenBao | OpenBao; derived token ~1h, minted per request | private key quarterly or on suspicion; tokens need no rotation | mint per-request tokens; never touch the PEM |
| **Poller** (C3) | notifications PAT (`notifications` only) | human in provider UI | OpenBao → env; agent-profile `hosts.yml` only if file-backed needed | human at provider, then `converge --rotate`; confirm expiry header | poll and report the `expires-at` header; a missing header = investigate |
| **OpenBao root / unseal** | root token | human ceremony (KeePassXC → `secret-tool`) | per-session env only; `~/.vault-token` must NOT exist | human only, per authorised operation | inline `BAO_TOKEN="$(secret-tool lookup …)"` per command **only when explicitly authorised**; never `export`/`eval`-persist |
| **Host-plane records** (agent-provisioned) | `secret/data/host/agent/gh`, `.../gt` properties (ADR-111) | agent (`mise run host:seed`) under the one authorised unlock; overwrite needs `--rotate` + ack | OpenBao only, never ESO-projected (D6) | create is plumbing; rotate on demand with `--rotate` + ack | seed absent records, ack'd rotations; values on stdin, never echoed, never in argv |
| **Forgejo scoped tokens** (agent-minted) | `forgejo_admin_token`, `forgejo_registry_token`, `renovate-bot` PAT | agent (`mise run host:mint`) inside the `scripts/host-mint.manifest` ceiling, with an ack in the plan's Log | OpenBao → one process env; never keyring, git or SOPS | mint-use-DELETE per session; the standing token rotates on a 90d human trigger | request, mint within the ceiling, revoke by id from the audit line; never `all`, never a scope above the ceiling |
| **Agent host-plane read** (`ntfy-reader`) | `agent-reader` ntfy access token (`ro` on the four alert topics) | agent seeds nothing: the token is minted once in the ntfy pod with `ntfy token add agent-reader` and seated by `mise run host:seed` under the root pop-up | OpenBao only, `secret/data/host/agent/ntfy-reader` property `token`; never git, SOPS, keyring or a shared `phone` token | re-mint in the pod, then `host:seed --rotate` + ack; losing the record or the token costs exactly that pair (a re-mint plus a re-seed), nothing else | read it through the session child (`mise run ntfy:agent -- poll`), never print it, verify by the poll succeeding; propose actions, never act |
| **Workload payloads** (ESO contract) | `k8s/<ns>/<app>` properties | converge (generated) / provider (external) / human ceremony (`human-ceremony`, `preserve`) | OpenBao only; projected by ESO | per `rotationClass` (see [rotation tree](secret-rotation-decision-tree.md)) | additive converge, `force-sync` annotate, `audit --live`; never `bao kv get` values into output |
| **Alerting-path SOPS** | `ntfy` bearer, Forgejo webhook secret | human encrypts (`sops -e -i`) | ciphertext in git; Flux decrypts in cluster | human re-encrypt / `updatekeys` | reconcile-checks and handshake proofs; never `sops -d` into a transcript |
| **TLS / serving certs** | `Certificate` keypairs | `cert-manager` | `Secret` in `etcd`, served publicly | automatic in-place renewal; delete-Secret reissue on compromise | verify by handshake (`s_client … -dates`), never decode the Secret |

## Authorisation boundaries (agents)

1. Root-token use needs explicit authorisation **for that operation**. One
   authorised read is not a standing grant.
2. Every agent shell is a fresh process: inline the substitution per command
   (`BAO_TOKEN="$(...)" bao ...`); `eval`/`export` never survives.
3. `mise run bao:*` backends only. No ad-hoc `bao kv` invention, no
   resolving SOPS paths to "check material". The one sanctioned writer is
   `mise run host:seed` (host plane only — it refuses a `k8s/*` path, D6).
4. On suspected leak: revoke at the source first (provider UI), then rotate
   the class ceremony, then check the spread (OpenBao, `hosts.yml`,
   keyring, transcripts). Record class + date + blast radius.

## Pointers (doctrine, not duplication)

- Credential ceremonies: [github-credentials-runbook](github-credentials-runbook.md).
- What the one unlock authorizes, and what is a control: [ADR-111](../adr/111-host-credential-provisioning-under-one-unlock.md).
- Host-plane routes and the ack rule: [host-credential-standard](../conventions/host-credential-standard.md) §6.
- Payload shape/rotation fields: [payload contract](../conventions/external-secrets-contract.md).
- Live-operator HOW: [bao-operator skill](../../.agents/skills/bao-operator/SKILL.md).
- Never-dereference rule + verify-by-effect: secret-management guide §6.
