# Publish / Redaction Rules

**Principle:** FORMA is publishable, MATERIAL never is. Shapes, paths,
property names, key names, labels, exit codes and digests may appear in
docs, issues, PRs and the portfolio site. Values, tokens, private keys and
anything that derives a value may not — not in plaintext, not redacted with
reversible masking, not as a "length probe" beyond what converge/audit
already log.

Normative background: secret-management guide §6 (never dereference a live
`Secret`), the payload contract §1 ("no value, length probe, diff or log
line may carry secret material"), the
[bao-operator skill](../../.agents/skills/bao-operator/SKILL.md) ("diagnose
without printing a value").

## ALLOW (FORMA — safe to publish)

- Contract stanzas: namespace, path (`k8s/<ns>/<app>`), property names,
  generators (`random:hex32`, `external:ENV_NAME`, `human-ceremony`),
  `rotationClass`/`rotationOwner`, target Secret names and key names.
- Manifest metadata: `ExternalSecret` names, namespaces, `refreshInterval`,
  store names, `Ready`/`SecretSynced` condition states.
- Operational facts: command lines with placeholders, audit labels and exit
  codes, `INFO`/`WARN`/`ERROR` lines with names only, digest prefixes used
  as equality checks (`sha256sum | cut -c1-16` compared, never reversed).
- Public cryptographic facts: recipient descriptions (`human workstation`
  identity vs `flux-operator` identity), the fact that `.sops.yaml` is
  multi-recipient — never its literal content pasted into a publishable
  surface.
- Served certificates as served: serial, dates, SANs from the live
  handshake (`openssl s_client ... | openssl x509 -noout -serial -dates`).
  A served certificate is public; the `Secret` holding it is not.

## DENY (MATERIAL — never publish, print, commit or paste)

- Values: tokens, passwords, private keys, age identities, `BAO_TOKEN`,
  `GH_TOKEN`, `*.env` contents, SOPS ciphertext discussed as "proof".
- Files: `.sops.yaml` (do not `cat`/quote it into chat or docs),
  `*secret*`, `*credential*`, `*key*` files, `hosts.yml`, `.env`,
  `keys.txt` / `*-athanor.txt`, live `Secret` `.data` in any output form
  (`-o yaml`, `-o jsonpath='{.data}'`, `custom-columns` on `.data`).
- Commands that print values: `bao kv get` without `-field` discipline
  piped anywhere persistent, `kubectl get secret -o yaml`, decoding any
  `tls.crt` out of a `Secret`, `sops -d` output pasted anywhere.
- Digests of nothing: `e3b0c44298fc1c14` (empty-string sha256) presented
  as a comparison — it proves the read failed, not that values match.

## Safe idioms (copy these, not the leaking ones)

| Intent | Leaking (never) | Safe |
| :--- | :--- | :--- |
| Which keys? | `-o jsonpath='{.data}'`, `-o yaml` | `-o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'` |
| Does key X exist? | same three | safe idiom piped to `grep -x <key>` |
| Same value both sides? | printing both | compare `sha256sum \| cut -c1-16` prefixes |
| Cert renewed? | decoding the Secret | live handshake: `openssl s_client` dates/serial |
| Synced? | reading the Secret | `ExternalSecret` `Ready` condition |

## Agent hard rules

1. Name the Secret, never dereference it. `.data` *is* the values map.
2. A value printed into a transcript has left the cluster: remediation is
   rotation (delete the `Secret`, let cert-manager/ESO reissue), not an
   edit.
3. `mise` backends only for converge/audit; never resolve a SOPS path, a
   `*secret*` file or a live `Secret` to "check material".
4. Screenshots, pastes and CI logs get the same review as the markdown:
   build-time subset → corpus → site boundary (no raw manifest with
   material ever enters the corpus).

## Review checklist (before any publish)

- [ ] No value, token, key or digest-of-empty anywhere in the diff.
- [ ] Every `Secret` reference names it or lists key names only.
- [ ] Every "proof" is an effect (condition, handshake, consumer log), not
  an artifact read.
- [ ] File paths quoted are FORMA (`contract.yaml`, manifests), never
  MATERIAL (`.sops.yaml` content, `*secret*`/`*credential*` files).
