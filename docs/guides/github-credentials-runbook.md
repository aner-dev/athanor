# GitHub Credentials Runbook (provision, rotate, revoke)

Operational companion to
[`docs/conventions/github-cli-standard.md`](../conventions/github-cli-standard.md).
That document owns the **rules** (which credential, which scope, which
profile). This one owns the **ceremonies**: how each credential is minted,
where it lands, how it is rotated, how it is verified, and what to do when
one leaks.

GitHub is a **mirror and portfolio** in this repo. `forgejo` is canonical;
`github`, `github-backup` and `origin` are mirrors. The credentials below
exist for API work (upstream issues, notifications, repo metadata) — never
for pushing feature branches.

## The four classes at a glance

| Class | Credential | Where it lives | TTL | Verify by effect |
| :--- | :--- | :--- | :--- | :--- |
| **C1** | classic PAT, scopes `repo` + `read:org` | OS keyring (human profile) **or** OpenBao → env for the tooling | 90d (manual rotation) | `gh auth status` → names + `Token scopes:` |
| **C1a** | classic PAT, the narrowest scope that opens issues on third-party repos | OpenBao → env, agent profile | 90d + expiry check | the publish names the acting account |
| **C2** | GitHub App installation token (or a fine-grained PAT as fallback) | OpenBao → env | ~1h, minted per request | the API call that needed it |
| **C3** | classic PAT, scope `notifications` **only** | OpenBao → env | 90d + expiry-header check | the expiry header on a poll |

Two facts drive every rule below:

- **The keyring holds one credential per (host, account)** — upstream
  `keyring.Set("gh:<host>", account, token)`. A second login for the same
  account overwrites the first. So the agent credential never goes in the
  keyring.
- **A classic PAT is minted with the scopes you tick**, and every extra
  scope is permanent blast radius. One class, one scope set.

---

## C1 — human credential (daily use, external issues)

### Provision

1. Open <https://github.com/settings/tokens> → **Generate new token
   (classic)**. Not the fine-grained page: fine-grained tokens are bound to
   repositories you own and cannot open issues on third-party repositories.
2. Name it `homelab-c1` and set the expiry to **90 days**.
3. Tick **only**: `repo`, `read:org`.
   - Do **not** tick `workflow` — `gh` advertises it but does not require it
     (verified), and it grants write access to `.github/workflows/**`. This
     repo's CI lives in `.forgejo/workflows/`.
   - Do **not** tick `audit_log` (org-admin read), `notifications` (that is
     C3), `write:discussion`, `public_repo` (redundant with `repo`),
     `user:email` or `user:follow` (write on your own account).
4. **Human-only, interactive:** in the human's own terminal, log in. An agent
   never runs this command — it writes to the keyring; agents use the harness
   (`c1a`/`c3`) instead. **Answer "Skip" to the SSH key upload** — the key is
   already registered, and re-uploading it fails with "key is already in use"
   and aborts the flow:

   ```sh
   gh auth login   # human-only: interactive keyring path, never an agent command
   # GitHub.com -> HTTPS -> Skip (SSH key upload) -> Paste an authentication token
   ```

5. Paste the token at the prompt. It is stored in the OS keyring, under the
   human profile. **Never paste it into a chat, a file, a commit or a
   transcript.**

### Two homes, and why the second one exists

C1 can live in the keyring (the `gh auth login` path above) or in OpenBao
(`secret/data/host/agent/gh`, property `github_human_token`, materialised by
the harness with `--credential c1`). The keyring copy is the one `gh auth
login` creates, and it has two problems that the OpenBao copy does not:

- **It asks for access on every command.** `gh` reads the keyring per
  process, and KeePassXC 2.7 authorises per D-Bus connection, so every
  `gh` invocation pops the access dialog. "Allow always" only lasted for
  the one process.
- **It dies with the vault closed.** With the database locked, the Secret
  Service exposes nothing and `gh` fails with
  `{"message": "Requires authentication"}` (observed 2026-10-19). A daily
  tool MUST NOT depend on a GUI unlock.

So the recommended end state is: **the keyring copy is what `gh auth login`
manages, and the OpenBao copy is what the tooling uses.** The keyring entry
stays as the human's interactive path; the OpenBao copy is the one the
harness materialises.

```sh
mise run gh:agent -- --credential c1 api user     # C1 from OpenBao, no keyring read
mise run gh:issue:new -- --credential c1 --repo OWNER/NAME --title "..." --body-file /tmp/issue.md
```

Every `mise run gh:*` entry point defaults to an **OpenBao** class — `c1a`
for `gh:whoami`, `gh:issue:new` and `gh:agent`, `c3` for `gh:notify:poll` and
`gh:notify:push`, `broker` for `gh:token` — and a failed OpenBao read is
fatal: it names the record path and the property and never falls back to the
keyring. The keyring is reachable only by asking for it, with `--credential
human` (or `--profile human` on the harness).

Rotating C1 means writing the new value to **both** places (one mint, two
writes), then revoking the old token in the GitHub UI.

### Verify (by effect, never by printing the value)

```sh
mise run gh:whoami                            # profile, host, record/property, account name
mise run gh:whoami -- --credential c1         # the human acting account, from OpenBao
scripts/gh-harness.sh --credential c1 run api user --jq .login   # the account that will act
gh auth status                                # human/keyring path only: names + "Token scopes:"
```

Expect: account `aner-dev` (or `aner` if you switched), scopes
`'read:org', 'repo'`.

### Rotate (every 90 days, or on suspicion)

1. Mint a new token with the same scope set, as above.
2. `gh auth login` again and paste it. The login is **additive**: "You were
   already logged in to this account" is expected, and the new token replaces
   the old one in the keyring.
3. Verify the scopes and the acting account.
4. Revoke the OLD token in <https://github.com/settings/tokens> — the
   keyring slot was already overwritten, so revoking it is what actually
   retires it.
5. Record the rotation in the tracker.

### Multiple accounts

`gh auth switch` swaps the active account for a host; `gh auth status` shows
every account with its scopes. Two accounts on `github.com` are supported
since gh 2.40. **One account, one live token** — `gh auth switch` does not
give a single account two credentials.

---

## C1a — agent issue-filer credential (the agent's own)

C1 is the human's. The keyring holds one credential per (host, account), so
an agent that needs to open an issue on a third-party repository needs its
**own** narrow credential, in the repo's machine-material home.

### Provision

1. <https://github.com/settings/tokens> → **Generate new token (classic)**.
2. Name it `homelab-c1a-issue-filer`, expiry **90 days**.
3. Tick the narrowest scope that can open an issue in a repository you do
   not own. See "Scope verification" below — the candidate is
   `public_repo`, and it is **not yet proven**.
4. Use a **dedicated account** for the agent identity where possible: the
   keyring slot for that (host, account) pair then belongs to the human
   alone, and upstream traffic is attributable.

### Where it lands

- **OpenBao**, in the host-plane agent record — never in the keyring, never
  in git, never in SOPS (ADR-088 §6 rejects a SOPS material store).

  ```
  path:     secret/data/host/agent/gh
  property: github_issue_filer_token
  ```

  One record, one property per agent class (`github_issue_filer_token` for
  C1a, `github_notifications_token` for the host copy of C3).
- The harness materialises it and hands it to the child process as
  `GH_TOKEN`; the agent profile is forced, so the keyring slot stays with
  the human login.

  ```sh
  mise run gh:agent -- api user
  mise run gh:issue:new -- --credential c1a --repo OWNER/NAME --title "..." --body-file /tmp/issue.md
  ```

- The **workload** copy of a credential is a different thing: it belongs to
  the secret payload contract (a `k8s/<ns>/<app>` record projected by ESO).
  Host-plane material and workload-plane material are separate records with
  one shared human rotation ceremony.

### Scope verification (OPEN — the scope is not yet proven)

GitHub's scope table does not enumerate "issues" under any scope. `repo`
is documented as "full access to public and private repositories";
`public_repo` as "limits access to public repositories"; a token with **no**
scope gets "read-only access to public information". The REST docs say only
that "any user with pull access to a repository can create an issue". So
`public_repo` is the **candidate** for the narrowest workable scope, not a
verified fact.

Prove it before trusting it:

1. Mint a throwaway classic PAT with **only** `public_repo`.
2. Create and immediately close a test issue in a public sandbox repo:

   ```sh
   GH_TOKEN=<throwaway> gh issue create --repo octocat/hello-world --title "gh-harness scope probe" --body-file /tmp/probe.md
   GH_TOKEN=<throwaway> gh issue close 1 --repo octocat/hello-world
   ```

3. If it 403s, read the `X-Accepted-OAuth-Scopes` header of the response —
   GitHub returns the scopes the endpoint accepts:

   ```sh
   GH_TOKEN=<throwaway> gh api -i repos/octocat/hello-world/issues -X POST -f title=probe 2>&1 | grep -i 'x-accepted-oauth-scopes'
   ```

4. Record the outcome here and set the scope accordingly: `public_repo` if
   the probe passes, `repo` if it does not (and note the larger blast
   radius).

The architecture does not depend on the outcome: the scope is a value in one
property, not a structural decision.

### Verify

```sh
mise run gh:agent -- api user        # the acting account, never the token
```

### Rotate (every 90 days, or on suspicion)

1. Mint a new C1a token with the same scope set.
2. Write the new value to OpenBao (the operator ceremony for the host
   record), then re-read it through the harness.
3. `mise run gh:agent -- api user` and confirm the acting account.
4. Revoke the old token in the GitHub UI.
5. If the workload plane uses the same credential, rotate that record too
   (one mint, two writes) and re-run `mise run bao:audit --live`.

---

## C2 — machine credential (automation on our own repositories)

Use it for labels, releases, PR automation and mirror metadata. **Not** for
issues on third-party repositories and **not** for notifications: a GitHub
App can do neither.

### Provision (GitHub App — preferred)

1. <https://github.com/settings/apps> → **New GitHub App**.
2. Grant the minimum permissions the automation needs, and nothing else.
3. Install it on **our own repositories only**.
4. Generate a private key and store the PEM in OpenBao. The private key is
   the durable secret; the installation token is derived from it per request
   and lives ~1h.

There is no long-lived token to rotate: the installation token is minted per
request and expires in about an hour. What needs rotation is the **private
key** — quarterly, or on suspicion: generate a new key in the App settings,
write it to OpenBao, and delete the old one. Consumers pick it up on the
next External Secrets refresh.

### Fine-grained fallback

If an App is unwanted, a **fine-grained PAT** limited to selected
repositories works for the same automations on our own repos. Its
disadvantages: it is a standing credential with no automatic rotation (give
it 90 days and check the expiry), and it does not unlock the third-party
capabilities that keep C1 alive. Document the choice when you use it.

---

## C3 — notifications credential (the poller)

### Provision

1. <https://github.com/settings/tokens> → **Generate new token (classic)**.
2. Name it `homelab-c3-notifications`, expiry **90 days**.
3. Tick **exactly one scope**: `notifications`.

The Notifications API rejects fine-grained tokens with a documented 403.
Diagnose by prefix: `github_pat_` (fine-grained) fails, `ghp_` (classic)
works.

### Where it lands

- **Never in the keyring** — that slot belongs to C1 for the same account.
- **Never in git, never in SOPS**: ADR-088 §6 rejects a SOPS material store,
  and material lives in OpenBao only.
- **Canonical path**: OpenBao → env. For the in-cluster poller the payload is
  declared in the secret payload contract:

  ```yaml
  - namespace: <poller namespace>
    path: k8s/<namespace>/<app>
    responsibility: secrets
    target:
      secretName: <app>-secrets
      keys:
        github_notifications_token: GITHUB_NOTIFICATIONS_TOKEN
    properties:
      - name: github_notifications_token
        generator: external:GH_NOTIFICATIONS_TOKEN
        rotationClass: external
        rotationOwner: github
  ```

  Then `mise run bao:converge`, add the `ExternalSecret` with the contract's
  target name, and confirm with `mise run bao:audit --live`.
- **Host-side, when a file-backed credential is needed**:
  `gh auth login --with-token --insecure-storage` against the **agent**
  profile only — the token then lives in `~/.config/gh-agent/hosts.yml`
  (mode 0600) and never touches the keyring. The **preferred** host path is
  the OpenBao materialisation, same as C1a: the host copy of the record
  (`secret/data/host/agent/gh`, property `github_notifications_token`) is
  read at runtime by the harness, which hands it to the child process as
  `GH_TOKEN`:

  ```sh
  mise run gh:notify:poll     # c3 is the default for both notify tasks
  mise run gh:notify:push
  ```

  The host copy and the workload copy are two records with one rotation
  ceremony: mint once, write to both.

### Verify

```sh
scripts/gh-harness.sh --credential c3 run api -i /notifications | grep -i '^expires-at:'
```

A classic PAT carries an expiry header. The poller prints it on every run
(`# token-expiry: ...`); a **missing** header means the credential is not
the expected PAT — investigate, do not ignore it.

### Rotate (every 90 days)

1. Mint a new C3 token (same single scope).
2. Write the new value to OpenBao — via the operator ceremony for
   `external:` properties, then
   `mise run bao:converge -- --rotate k8s/<ns>/<app>.github_notifications_token`.
3. Wait for the ESO refresh, then confirm the new expiry header on a poll.
4. Revoke the old token in the GitHub UI.

Rotation is a **human ceremony at the provider** (GitHub cannot rotate a PAT
for you); the contract records it as `rotationClass: external`,
`rotationOwner: github`.

---

## Expiry checks

| Credential | Signal | Meaning |
| :--- | :--- | :--- |
| C1 | `gh auth status` shows `Token scopes:` | classic token; scopes visible |
| C2 | installation token expires in ~1h | no action: it is minted per request |
| C3 | `expires-at` response header | the PAT's own expiry; a missing header means the wrong credential type |

Never derive an expiry by reading a token. Read the header, or the
`Token scopes:` line.

---

## Revocation runbook (suspected leak)

1. **Revoke at the source first**: <https://github.com/settings/tokens>
   (or the App's settings). This is the step that actually stops the
   credential — deleting it locally does nothing.
2. **Rotate the affected class** with the ceremony above. C1 and C3 are
   independent credentials; rotating one does not rotate the other.
3. **Check the blast radius by class**: a C1 leak means full `repo` access as
   that account; a C2 leak means the App's permissions; a C3 leak means
   notification reads only.
4. **Check where it may have spread**: OpenBao (the value), the agent
   profile's `hosts.yml`, the keyring, and any transcript where it was
   pasted. A token in a chat transcript is compromised by definition.
5. **Record it** in the tracker Log, with the class, the date and the
   blast radius.

---

## Verification table

| Command | Expected |
| :--- | :--- |
| `mise run gh:whoami` | profile, host, gh version, account name and the OpenBao record/property it came from — no token line, no keyring read |
| `gh auth status` | human/keyring path only: account + `Token scopes:` (classic) |
| `scripts/gh-harness.sh --credential c1 run api user --jq .login` | the acting account of that credential (OpenBao, no keyring read) |
| `mise run gh:issue:new -- --repo OWNER/REPO --title "..." --body-file B` | a DRAFT with the acting account from OpenBao (c1a default), nothing published |
| `mise run gh:issue:new -- --credential c1 --repo OWNER/REPO --title "..." --body-file B` | the same draft under the human credential — still from OpenBao, no keyring read |
| `mise run gh:agent -- api user` | the **agent** acting account, materialised from OpenBao — no token in the output |
| `mise run gh:agent -- --credential c1 api user` | the **human** acting account, materialised from OpenBao — no keyring read, no access dialog |
| `mise run gh:token -- --purpose repo-metadata --ttl 15` | an installation token on stdout once, plus the `token_sha256=` audit line on stderr |
| `scripts/gh-harness.sh --credential c3 run api -i /notifications` | HTTP 200 + `expires-at` header (C3) |
| `mise run bao:audit --live` | green (C3/C2 payloads) |

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `gh auth login` rejects the pasted token | it is fine-grained (`github_pat_`) or misses `repo`/`read:org` — mint a classic PAT with the C1 scope set |
| `gh auth login` aborts at the SSH key upload | the key is already registered — answer "Skip" |
| `gh` reports no logins in an agent sandbox | `GH_CONFIG_DIR` unset — pin it to the profile (standard §1) |
| the agent profile behaves like the human account | the profile has no `hosts.yml` entry for the host and `gh` fell back to the keyring — provision the profile (standard §1) |
| `gh api notifications` → 403 | fine-grained token; the API needs a classic `notifications` PAT (C3) |
| `gh api` → 401 right after injecting a token | wrong env var name, or `GITHUB_TOKEN` shadowed `GH_TOKEN`; set exactly one |
| every `gh` command pops a KeePassXC access dialog | a bare `gh` (or an explicit `--credential human`) reads the keyring, and KeePassXC 2.7 authorises per D-Bus connection. Route the command through `scripts/gh-harness.sh` / `mise run gh:*`, whose defaults are the OpenBao classes (`c1a`, `c3`) — standard §1. A dialog on `mise run gh:*` instead means the one `bao:auth` root-token pop-up, or that the KeePassXC machine DB is not provisioned: both live outside the gh credential path |
| `cannot read property '…' from OpenBao (secret/data/host/agent/gh)` | the harness names the record and the property and stops there — there is no keyring fallback. Reachability before the token (`mise run` already defaults `BAO_ADDR=https://bao.athanor.local`, ADR-118, and a manual forward is break-glass), then one authorised pop-up per shell: `eval "$(mise run bao:auth)"`, keyfile-first so it is dialog-free once the machine DB exists. `property '…' not found` means the record lacks that property — fix the record, never the harness |
| `an env token (GH_TOKEN/GITHUB_TOKEN) is already set` | exactly one credential in play: unset the inherited token, or ask for the class you want |
| `gh` fails with `{"message": "Requires authentication"}` | a bare `gh` is reading the keyring while the vault is closed, so the Secret Service exposes nothing. Use the OpenBao path instead: `mise run gh:*` (defaults `c1a`/`c3`) or `--credential c1`/`c1a`/`c3` on the harness |

## References

- `docs/conventions/github-cli-standard.md` — the normative standard.
- `docs/conventions/external-secrets-contract.md` and
  `docs/adr/088-secret-payload-contract.md` — the payload contract and its
  ADR. Both land with `feat/secrets-payload-contract`; until then the
  contract entry in the C3 section above is the shape to apply when it
  arrives.
- `docs/guides/homelab-secret-management.md` — the secrets plane.
- `scripts/gh-harness.sh` — the wrapper (`whoami`, `issue-new`, `notify-poll`).
- `.agents/skills/gh-core/SKILL.md` — profiles, classes, forbidden list.
- `.agents/skills/gh-notifications/SKILL.md` — the poller and the ntfy contract.
