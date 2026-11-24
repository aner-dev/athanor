# Navidrome client password — GitOps Job

**Outcome:** a Subsonic client (Supersonic) can authenticate to Navidrome with a
password that lives in OpenBao, not in the client config, the repo or a shell
command. The password is installed on the Navidrome **server** by a suspended,
human-triggered Job; Supersonic then uses those same credentials for `/rest`.

## Why this exists

Navidrome is the server; Supersonic is a separate client. Browser SSO through
Authelia protects the web UI route only — it does not apply to `/rest`, which
is what Subsonic clients call. The credentials must therefore exist in
Navidrome first, and only then be entered in the Supersonic UI (stored in the
OS keyring). See [Supersonic desktop config](supersonic-desktop-config.md).

## Values and ownership

The ADR-088 contract payload `k8s/media/navidrome/client` (OpenBao KV v2
`secret/data/k8s/media/navidrome/client`) carries three keys:

| Key | Meaning |
| --- | --- |
| `admin_username` | existing Navidrome local user with admin rights |
| `admin_password` | that user's **current** password, used only for the login step |
| `client_password` | desired password for that same user, presented by Subsonic clients |

The ExternalSecret projects them into `media/navidrome-admin`; the Job mounts
them as files. No value is ever printed, echoed into a command line, or
committed.

## One-time / new password

1. Stage the three values in the OpenBao record through the normal human
   ceremony (the values never pass through a transcript or git).
2. Approve the `contracts/contract.yaml` diff that declares the payload, then
   converge and check the manifest side:

   ```sh
   mise run bao:converge
   mise run bao:audit
   ```

   Flux/ESO then creates or refreshes `media/navidrome-admin`.
3. Trigger the Job by hand (the CronJob is `suspend: true`; its schedule never
   fires on its own):

   ```sh
   kubectl -n media create job "navidrome-set-client-password-$(date +%Y%m%d%H%M%S)" \
     --from=cronjob/navidrome-set-client-password
   ```

4. Verify the outcome:

   ```sh
   kubectl -n media logs job/<job-name>
   ```

   `status=password_set` means the password was changed and a Subsonic `ping`
   with the new value succeeded; `status=already_set` means the stored value
   already worked and nothing was written. Any `status=error step=...` is a
   failure — inspect the Job, not the Secret. Finally, sign in from Supersonic
   with the same username and `client_password`.

## Rotation

The Job always logs in as `admin_username` first, so the three keys move in
two steps:

1. Put the **current** valid password in `admin_password` and the **desired
   new** password in `client_password`; converge and trigger the Job.
2. After `status=password_set`, stage the new password into `admin_password`
   as well and converge again, so the next rotation can authenticate.

## Rollback

Re-stage the previous `client_password` (with `admin_password` set to the
password valid at that moment), converge, and trigger the Job again. The
Subsonic `ping` check makes the Job idempotent: a value that already works is
reported as `status=already_set` and is not rewritten.
