# ODD: Codeberg fallback credential — one Secret name across IaC and cluster

**Status:** implemented, `tofu validate` blocked (no init state) · **Date:** 2026-11-20
**Branch:** `fix/codeberg-fallback-credential` · **Base:** `forgejo/main` @ `de33152c9`
**Route:** delegated Writer slice (parent owns review, commit, push, merge)
**TDD:** exception — no runnable deterministic test exists for an HCL/secret-name
reference; verification is `tofu fmt -check`, `tofu validate`, the kustomize render
gate and live read-only name inspection (all pasted below). No RED evidence is claimed.
**Cluster mutation:** none. No `tofu apply`, no `kubectl` write, no secret data read.

## Problem

The Codeberg recovery `GitRepository` asked for a Secret no module in `tofu/` or
`clusters/` declares, so the fallback could only work on the cluster where it had
been created by hand — and a rebuild from IaC would produce a fallback that fails
exactly when the recovery path is needed.

Measured on the base commit (re-verified, not taken on faith):

- `clusters/athanor/sources/codeberg-git.yaml:11` — `secretRef.name: flux-system-codeberg`
- `tofu/codeberg-recovery/base/main.tf:37` (base) — passed `name = "flux-system-codeberg-recovery"`
- `clusters/athanor/flux-system/flux-instance-codeberg-recovery.yaml:17` — `pullSecret: "flux-system-codeberg-recovery"`
- `grep -rn 'flux-system-codeberg"' tofu/ clusters/` → no match (exit 1).

### Root cause found while implementing (not in the original brief)

`tofu/flux-bootstrap/base/templates/secret.yaml.tpl:5` hard-codes
`name: flux-system` and **ignores its `name` argument**. Proven by rendering it:

```text
+ rendered_by_shared_template = <<-EOT
      apiVersion: v1
      kind: Secret
      metadata:
        name: flux-system        # <- passed "flux-system-codeberg-recovery"
```

So `tofu/codeberg-recovery/base/main.tf:37` on the base was **dead code**: the recovery
module would have written the Codeberg recovery key over `flux-system`, the Secret the
steady-state cluster clones from Forgejo with. A recovery bootstrap that overwrites the
primary deploy key is worse than the original defect.

## Specs

- **S1 — one Secret, one credential.** The recovery SSH key exists as exactly one
  Secret. No second copy under a second name (a duplicated bootstrap credential is a
  second rotation target).
- **S2 — the IaC creates the name the manifests reference.** From-scratch names agree:
  `tofu/codeberg-recovery` renders `flux-system-codeberg-recovery`;
  `clusters/athanor/sources/codeberg-git.yaml` (`secretRef.name`) and the recovery
  `FluxInstance` (`pullSecret`) both reference `flux-system-codeberg-recovery`.
- **S3 — the primary path is untouched.** `flux-system` (Forgejo deploy key, rendered by
  `tofu/flux-bootstrap`) keeps its name and consumers; the recovery module must never
  render a Secret called `flux-system`.
- **S4 — no cluster mutation from this worktree.** No `tofu apply`; no `kubectl` write;
  no Secret data read or printed.

## Candidate fixes

1. **Reference the Tofu name (chosen).** The manifest asks for
   `flux-system-codeberg-recovery`, the name the recovery module declares and the
   recovery `FluxInstance` already uses; the recovery module is fixed to actually emit
   that name (it was emitting `flux-system` because of the template defect).
2. **Make Tofu create the bare name too (rejected).** Two Secrets for one keypair on a
   recovery path — two names to rotate, two objects to keep in sync, and the One
   Secret would keep disagreeing with the `pullSecret`. Rejected explicitly by the task
   and by S1.
3. **Reference `flux-system` (rejected).** The name the broken template really emitted.
   It collides with the Forgejo deploy-key Secret: the fallback would authenticate to
   Codeberg with the Forgejo key (fails), and a recovery bootstrap would clobber the
   primary Secret (S3).

Why (1): it is the only candidate where a from-scratch recovery bootstrap has one
Secret, under the name both consumers ask for, and where the primary source is not at
risk. Two files changed, one side of the inconsistency (the reference), plus the dead
`name` argument in the module made real — no new Secret object is introduced anywhere.

## Changes

| File | Change |
|------|--------|
| `clusters/athanor/sources/codeberg-git.yaml` | `secretRef.name`: `flux-system-codeberg` → `flux-system-codeberg-recovery`, with a comment naming the producer and warning not to drift |
| `tofu/codeberg-recovery/base/main.tf` | `locals.recovery_secret_name` + `locals.recovery_secret_yaml` render the recovery Secret inline (name honoured); `managed_resources.secrets_yaml` uses it instead of the shared template, so the module can no longer emit `flux-system` |

Deliberately **not** changed: `tofu/flux-bootstrap/base/templates/secret.yaml.tpl`. Its
`name` argument is ignored, but `flux-bootstrap` passes exactly `flux-system`, which is
what it hard-codes, so that path behaves correctly. Fixing it to `${name}` is the right
follow-up (it is the root cause) but it is a second module's bootstrap path and was not
an allowed surface for this slice — recorded under Risks.

## Verification (commands and observed output)

```text
$ cd tofu/codeberg-recovery/base && tofu fmt -check -diff ; echo exit=$?
exit=0
```

```text
$ tofu validate -no-color ; echo exit=$?
Error: Module not installed
  on main.tf line 51:
  51: module "flux_operator_recovery" {
This module is not yet installed. Run "tofu init" to install all modules
required by this configuration.
validate_exit=1
```

**`tofu plan` was not possible.** There is no init state in the module (`ls -a` shows no
`.terraform`, no `.terraform.lock.hcl`), so `validate` and `plan` both stop at
`Module not installed`. `tofu init` was **not** run: it needs the network to fetch
`controlplaneio-fluxcd/flux-operator-bootstrap` and four providers, which the slice was
not authorized to do. A plan would additionally require `codeberg_token` and
`age_private_key` (both `sensitive`) and would fail on
`file("${path.module}/templates/flux-instance-codeberg.yaml")`, which does not exist
(Risks, R3).

The HCL that replaces the shared template was proven in a throwaway `/tmp` config
(no providers, no state, no network):

```text
$ tofu plan -no-color      # in /tmp/tofu-render-check.ZGd2lh
+ rendered_by_heredoc = <<-EOT
      apiVersion: v1
      kind: Secret
      metadata:
        name: flux-system-codeberg-recovery
        namespace: flux-system
      type: Opaque
      data:
        identity: LS0tLS1CRUdJTiBPUEVOU1NIIFBSSVZBVEUgS0VZLS0tLS0K...
        known_hosts: Y29kZWJlcmcub3JnIHNzaC1lZDI1NTE5IEFBQUFDM056YUMxbFpESTFOVEU1...
```

(base64 of throwaway placeholders — no real key, no cluster data). Indentation stripping
and both `base64encode(trimspace(...))` calls render valid YAML under the intended name.

Kustomize render gate on the affected paths:

```text
$ scripts/validate-kustomize.sh clusters/athanor/sources
---
PASS: 1 | FAIL: 0 | SKIP (empty): 0
exit=0

$ scripts/validate-kustomize.sh clusters/athanor
---
PASS: 3 | FAIL: 0 | SKIP (empty): 0
exit=0

$ kustomize build clusters/athanor/sources
...
    secretRef:
      name: flux-system-codeberg-recovery
  url: ssh://git@codeberg.org/aner/homelab.git
```

Live cluster, names only (no `.data`, no values):

```text
$ kubectl get secret -n flux-system --no-headers -o custom-columns='NAME:.metadata.name'
flux-operator-entitlement
flux-system
flux-system-codeberg            <- out-of-band; the fallback works only because of this
flux-system-flux-operator-web-config
forgejo-receiver-token
forgejo-token
ntfy-auth
... (helm release records omitted)
sops-age

$ kubectl get gitrepository -n flux-system -o custom-columns='NAME:.metadata.name,READY:.status.conditions[0].status,REASON:.status.conditions[0].reason'
flux-system                              True   Succeeded
flux-system-codeberg-recovery-fallback   True   Succeeded
```

`flux-system-codeberg-recovery` does **not** exist live; the fallback is healthy because
of the out-of-band `flux-system-codeberg`.

## Risks and operator-visible consequences

- **R1 — the running fallback goes `Ready=False` at merge time.** Flux reconciles
  `codeberg-git.yaml` within `interval: 10m` and will ask for
  `flux-system-codeberg-recovery`, which the cluster lacks. The object is a passive
  recovery source, so nothing in steady state breaks, but the fallback is degraded until
  the Secret exists under the new name. **Remediation is a rename, not an apply:** the
  operator moves the single existing credential to the new name (create
  `flux-system-codeberg-recovery` from the current object, delete
  `flux-system-codeberg`), ideally before merge. That is a bootstrap-credential
  operation — operator-executed, one Secret in and one out, no copy left behind.
- **R2 — no `tofu apply` is needed for the running cluster.** The recovery module writes
  this Secret only during a recovery bootstrap; steady state does not consume Tofu here.
  Apply remains unnecessary *and* currently impossible (R3). If it is ever run, it
  creates `flux-system-codeberg-recovery` and no longer touches `flux-system` (S3), but
  it also re-bootstraps Flux Operator on a healthy cluster — do not do that casually.
- **R3 — the recovery module still cannot plan (pre-existing, out of scope).**
  `tofu/codeberg-recovery/base/main.tf` references
  `${path.module}/templates/flux-instance-codeberg.yaml`, and `tofu/codeberg-recovery/`
  has no `templates/` directory at all. The only copy of that FluxInstance lives,
  un-referenced by any kustomization, at
  `clusters/athanor/flux-system/flux-instance-codeberg-recovery.yaml`. A real recovery
  bootstrap would fail before rendering anything. Needs its own slice (and its
  `pullSecret` must stay `flux-system-codeberg-recovery`).
- **R4 — a from-scratch *normal* rebuild still has no fallback credential.** No Tofu
  module in the steady-state path creates the Codeberg Secret: `tofu/flux-bootstrap`
  creates only `flux-system` for Forgejo. So the fallback's credential is hand-created
  today by design, and this change does not alter that. Closing it needs a decision
  (ESO-managed Secret from OpenBao, or a documented bootstrap step) — not a name fix.
- **R5 — `flux-system-codeberg` may be the pre-Forgejo primary key,** not the recovery
  key. Names alone cannot tell, and reading the data is forbidden. If the rename in R1
  exposes a key whose public half is not registered on Codeberg
  (`gitea_repository_key.flux_recovery_key`), the fallback stays `Ready=False` and the
  real fix is to mint the recovery keypair (Tofu, then apply — a privileged ceremony).
- **R6 — the shared template's ignored `name` argument remains.** Recommended
  one-line follow-up for `tofu/flux-bootstrap/base/templates/secret.yaml.tpl`:
  `name: flux-system` → `name: ${name}` (its own comment says this was the intent).
  `flux-bootstrap` passes `flux-system`, so it is behaviour-preserving there. This slice
  works around it in the recovery module instead of editing a second module's bootstrap
  surface.
- **Scratch path (parent to remove):** `/tmp/tofu-render-check.ZGd2lh` — throwaway
  render proof, outside the worktree, contains only placeholder strings.

## Log

- Re-verified all four pieces of the brief; none was taken on faith.
- Found the deeper defect: the shared secret template ignores `name`, so the recovery
  module emitted `flux-system` (collision with the Forgejo deploy key) rather than
  `flux-system-codeberg-recovery`. Chose candidate 1 and made the declared name real by
  rendering the recovery Secret in the module; the shared template is left untouched.
- Verified: `tofu fmt -check` pass, `tofu validate` blocked at `Module not installed`
  (no init state; init needs network + sensitive vars, so `tofu plan` was not possible),
  kustomize gate pass on `clusters/athanor` and `clusters/athanor/sources`, live names
  read-only. No apply, no cluster write, no secret data read.
- Open: R1 operator rename (decision), R3 missing FluxInstance template, R4 no
  steady-state producer for the fallback credential, R6 template root cause.
