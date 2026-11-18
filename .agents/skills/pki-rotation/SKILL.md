---
name: pki-rotation
description: >
  Trigger: rotación PKI, OpenBao root rotation, trust anchor desalineado,
  x509 unknown authority, Athanor Homelab Root CA, ECDSA verification failure,
  gt tls failed, bundle no ancla la cadena. Diagnosticar y redistribuir la
  raíz OpenBao tras un tofu apply:bao: fingerprints, anchor, Bundle y trust
  de la workstation. Sin MATERIAL secreto.
license: Apache-2.0
---

# PKI Rotation

Scope: homelab repo only. A `tofu apply` can regenerate the OpenBao root (same
CN, new key): every consumer holding the old root breaks with `x509:
certificate signed by unknown authority ... CN=Athanor Homelab Root CA`.
Fix = redistribute the live root, never re-issue the leaf.

## Activation Contract

Apply when `gt`, `curl` or any TLS client fails against `*.athanor.local`
right after PKI/tofu movement, or when fingerprints disagree across
bao-live / tofu-state / in-cluster anchor / workstation store.

## Hard Rules

- **Never print PEM or key material.** Fingerprints (`-fingerprint -sha256`),
  subject/issuer/SKID/AKID only. A fingerprint IS the comparison — a value
  never needs to leave the pipe.
- **No PEM files on disk.** The safety policy blocks them. Pipe
  `bao read -field=certificate … | openssl …` or `… | kubectl … --from-file=…/dev/stdin`.
  Verify-before-write happens over pipes, never temp files.
- **Diagnose before writing.** Three independent roots can coexist with one CN
  (vault-live vs tofu-state vs in-cluster anchor). Replacing the anchor with
  the wrong one breaks MORE than the workstation. Authority is proven by
  AKID==SKID, never assumed from "latest".
- **Workstation system store is human-executed** (`doas` + `trust anchor` on
  Artix). The agent prepares the exact lines and the expected fingerprint;
  the human runs them. Same for any `update-ca-certificates`-class step.
- **One KeePassXC pop-up per task.** Batch all vault reads into ONE shell
  call (`eval "$(mise run bao:auth)"` once). Fresh agent processes never
  inherit `BAO_TOKEN`.

## Decision Gates

| Symptom | Action |
|---|---|
| TLS fail + route down (`curl https://bao.athanor.local/v1/sys/health` → non-2xx with `BAO_ADDR` set to the route) | Fix connectivity first — the route is the primary move: `export BAO_ADDR=https://bao.athanor.local`, no port-forward, no `-k` (a first-request `503` then `200` is a known Envoy flap: retry once). Not a credential problem. |
| TLS fail + route healthy, loopback `BAO_ADDR` (`curl 127.0.0.1:8200` → 000) | **Break-glass only**, behind the route health check above and only once the route itself is down: `kubectl port-forward -n openbao svc/openbao-openbao 8200:8200` (same backend the route uses). Fix the route instead of parking a permanent forward. |
| `bao read …/host/agent/gt` fails after the route answers | Record/property genuinely missing → `host:seed` (create) or `--rotate` + ack (overwrite). Never keyring fallback. |
| x509 unknown authority, route answers | This skill: fingerprint census → authority proof → redistribute. |
| SKID(root-live) == AKID(int-live) | Live root is authoritative. Anchor + workstation + stale exports align TO it. |
| Anchor already == live root | Skip replacement; the breakage is workstation-only (or a stale file like `~/athanor-root-ca.crt`). |

## Execution Steps

1. Census (ONE shell call, fingerprints only, never values):
   `bao read -field=certificate pki_root/cert/ca | openssl x509 -noout -subject -issuer -fingerprint -sha256`
   Same for `tofu … output -raw root_ca_certificate`, the served leaf
   (`kubectl -n kube-system get secret athanor-internal-wildcard-tls`), and
   the anchor (`kubectl -n cert-manager get secret athanor-root-ca`).
   Expectation from the 2026-11-09 episode: all three roots share
   `CN=Athanor Homelab Root CA` with DIFFERENT fingerprints — that is the
   signature of a regenerated root, not a wrong lookup.
2. Prove authority (pipes only): SKID of `pki_root/cert/ca` MUST equal AKID
   of `pki_int/cert/ca`. If it does, the live root signs the live chain —
   anchor everything else to it. If not, STOP: the vault itself is
   inconsistent, do not touch the anchor.
3. Replace the anchor (only on proven authority):
   `bao read -field=certificate pki_root/cert/ca | kubectl -n cert-manager create secret generic athanor-root-ca --from-file=ca.crt=/dev/stdin --dry-run=client -o yaml | kubectl apply -f -`
   Verify: anchor fingerprint == live root; propagated Bundle secret in a
   labeled ns (e.g. `forgejo-runner/athanor-homelab-root-ca-bundle`) matches too.
4. Hand the human the workstation lines (Artix shown; adapt per OS):
   export PEM → verify fingerprint EQUALS the live one (abort otherwise) →
   `doas tee /etc/ca-certificates/trust-source/anchors/athanor-homelab-root-ca.crt` →
   `doas trust extract-compat` →
   `curl -sS -o /dev/null -w '%{http_code}' https://forgejo.athanor.local/api/healthz` (want 200).
   NOTE: `SSL_CERT_FILE` alone REPLACES the pool (breaks public CAs); never use it solo.
5. Sweep stale exports: `~/athanor-root-ca.crt` and any file predating the
   rotation (check `openssl -fingerprint` vs live root). Refresh from the live
   Bundle secret or delete if nothing consumes it (the CI image procedure
   exports from the live Secret to `$TMPDIR`, never from home files).

## Output Contract

Return: the four fingerprints (bao-live / tofu-state / anchor / workstation
or file) with match/mismatch verdict; the AKID==SKID proof line; what was
replaced (anchor yes/no + new fingerprint); Bundle propagation evidence;
the human-executed lines + their `curl` result; open follow-ups
(tofu-state-vs-live drift, anchor-without-ESO-contract debt, CI image
rebuild `--no-cache` + re-pin, missing "reinstall root on workstation"
runbook).

## References

- `tofu/openbao/base/pki.tf` (root generate + intermediate); `outputs.tf:27-31` (`root_ca_certificate`).
- `infrastructure/controllers/extended/security/trust-manager/base/bundle-athanor-root-ca.yaml` (Bundle drinks `secret/cert-manager/athanor-root-ca`).
- `infrastructure/controllers/core/security/cert-manager/base/security/issuers/cluster-issuer-openbao-pki.yaml` + `infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-internal.yaml` (leaf chain).
- `docs/guides/ci-runner-images.md:198-275` (CA baked into runner image; rebuild procedure).
- `docs/conventions/host-credential-standard.md` §6 (host-plane records, `host:seed` rotation rule).
