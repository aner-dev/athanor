# Failure-Mode / Rotation Decision Tree

Companion to secret-management guide §§6–7 and contract §§8–9. Read those
for the mechanisms; this page only routes: *which failure am I in, what do
I run, how do I know it worked.*

## Start here

```
consumer broken / credential suspected
├── routine expiry (cert-manager Certificate near NotAfter)?
│   └── YES → do nothing: in-place renewal + Reloader roll is automatic.
│       Verify: live handshake dates moved (openssl s_client … -dates).
├── value exposed (printed, pasted, ex-holder)?
│   └── rotate at the SOURCE (§A below), never "unleak" the copy.
└── key itself compromised (private key / token mint abused)?
    └── reissue (§B below): delete the Secret, let the issuer mint fresh.
```

## §A. Rotate after an exposure (value lives elsewhere)

1. Change it where the `ExternalSecret` reads it: at the provider first
   for `rotationClass: external`, then
   `mise run bao:converge -- --rotate-external --rotate
   k8s/<ns>/<app>.<prop>`; for `generated`, plain `--rotate`; for SOPS
   alerting-path secrets, re-encrypt (see the
   [SOPS manual](sops-implementation-manual.md) §6).
2. Force the resync without editing the source:

   ```bash
   kubectl annotate externalsecret <name> -n <ns> \
     force-sync=$(date +%s) --overwrite
   ```

3. ESO rewrites the `Secret` **in place** → Reloader sees an update event
   and rolls the consumer automatically (annotation-gated per workload).
4. Verify by effect: consumer authenticates / handshake serves the new
   serial. "The Secret is newer" proves nothing.

## §B. Reissue after a key compromise

```bash
kubectl delete secret <name> -n <ns>
kubectl get secret <name> -n <ns>     # came back? (names only)
```

- Correct because the issuer (`cert-manager`, ESO re-projection) mints a
  fresh keypair the exposed key can never match.
- This is a *create* to Reloader: it **requires**
  `reloader.reloadOnCreate: true` (set in the Reloader `helm-release`;
  upstream default is `false`, under which a re-created `Secret` raises no
  event and the consumer keeps serving old material silently).
- Do **not** pair `reloadOnCreate: true` with `syncAfterRestart: true`:
  that combination re-rolls the whole cluster on every Reloader restart
  (stakater/Reloader#1016).
- Escape hatch if the consumer still does not roll (missing annotation):

  ```bash
  kubectl rollout restart deploy/<name> -n <ns>
  ```

## §C. Per-class routing (who actually rotates)

| `rotationClass` | Trigger | Path |
| :--- | :--- | :--- |
| `certificate` | expiry or key compromise | cert-manager renews in place (§A) or delete-Secret reissue (§B) |
| `database` | role/password change | `DatabaseRole` update, ESO reads the result, Reloader rolls |
| `external` | provider-side change or leak | provider ceremony first, then `converge --rotate-external --rotate` |
| `generated` | suspicion or schedule | `converge --rotate k8s/<ns>/<app>.<prop>` (`rotationOwner` mandatory) |
| `none` | leak only (nothing rotates it) | replace the static value at its source, audit reports it meanwhile |
| SOPS alerting path | leak or recipient change | `sops <file>` re-encrypt / `sops updatekeys`; Flux reconciles |

`--rotate` on an `adopt:<OLD>` property is an error: the source is a frozen
legacy value — use the provider ceremony, then restore the real generator.

## §D. Reloader semantics (the three people get wrong)

1. **In-place update → automatic roll** (the routine path). No flags needed.
2. **Delete + recreate → roll only if `reloadOnCreate: true`.** Otherwise
   silence: the pod keeps the old material mounted and nothing fires.
3. **Annotation-gated:** Reloader acts only on workloads carrying the
   annotation for the watched resource. Unannotated consumer + changed
   Secret = manual `rollout restart`.

## Verify-by-effect checklist (every path ends here)

- [ ] `ExternalSecret` condition `Ready=True` (never a `Secret` read).
- [ ] Consumer proves the new material: handshake dates/serial, or the
  consumer's own log (runner `declared successfully`, API 200, alert
  arrives).
- [ ] `mise run bao:audit --live` green (names only).
- [ ] Leaked value revoked at its source (GitHub tokens UI / deSEC panel-or-API
  with a managing token / Cloudflare dashboard-or-API), not just overwritten locally.
