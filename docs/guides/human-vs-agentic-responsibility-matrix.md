# Human vs Agentic Responsibility Matrix

Generalises the split already proven by the GitHub credentials runbook
(C1 human / C1a agent / C2 machine / C3 poller — see
[github-credentials-runbook](github-credentials-runbook.md)): one class,
one scope set, one home. The same three questions apply to every secret
class below: **who mints, who holds, who rotates.**

## The rule behind the table

- **Humans do ceremonies** (mint at the provider, paste once, approve).
  **Agents do plumbing** (converge, annotate, verify by effect) — only with
  explicit per-operation authorisation, never ambiently.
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
| **Workload payloads** (ESO contract) | `k8s/<ns>/<app>` properties | converge (generated) / provider (external) / human ceremony (`human-ceremony`, `preserve`) | OpenBao only; projected by ESO | per `rotationClass` (see [rotation tree](secret-rotation-decision-tree.md)) | additive converge, `force-sync` annotate, `audit --live`; never `bao kv get` values into output |
| **Alerting-path SOPS** | `ntfy` bearer, Forgejo webhook secret | human encrypts (`sops -e -i`) | ciphertext in git; Flux decrypts in cluster | human re-encrypt / `updatekeys` | reconcile-checks and handshake proofs; never `sops -d` into a transcript |
| **TLS / serving certs** | `Certificate` keypairs | `cert-manager` | `Secret` in `etcd`, served publicly | automatic in-place renewal; delete-Secret reissue on compromise | verify by handshake (`s_client … -dates`), never decode the Secret |

## Authorisation boundaries (agents)

1. Root-token use needs explicit authorisation **for that operation**. One
   authorised read is not a standing grant.
2. Every agent shell is a fresh process: inline the substitution per command
   (`BAO_TOKEN="$(...)" bao ...`); `eval`/`export` never survives.
3. `mise run bao:*` backends only. No ad-hoc `bao kv` invention, no
   resolving SOPS paths to "check material".
4. On suspected leak: revoke at the source first (provider UI), then rotate
   the class ceremony, then check the spread (OpenBao, `hosts.yml`,
   keyring, transcripts). Record class + date + blast radius.

## Pointers (doctrine, not duplication)

- Credential ceremonies: [github-credentials-runbook](github-credentials-runbook.md).
- Payload shape/rotation fields: [payload contract](../conventions/external-secrets-contract.md).
- Live-operator HOW: [bao-operator skill](../../.agents/skills/bao-operator/SKILL.md).
- Never-dereference rule + verify-by-effect: secret-management guide §6.
