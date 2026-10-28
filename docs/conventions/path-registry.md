# Path Families Registry

Mutable index of every standardized path family in this repo. Normative rules
live in each family's convention doc (or ADR); this file is only the registry.
Established by ADR-073. When a deployment introduces a NEW path family, add
its convention doc and register it here — no ADR amendment needed.

| Family | Convention | Rule (one line) | Status |
| :--- | :--- | :--- | :--- |
| Vault secret paths | `external-secrets-contract.md` (ADR-088) | `k8s/<namespace>/<app>[/<component>]` mount-relative for `remoteRef.key`; `secret/data/...` only in policies/commands | Accepted (ADR-088) |
| S3 buckets | ADR-047 | 4 buckets: `athanor-backups`, `athanor-vault`, `athanor-media`, `athanor-public` | Accepted |
| S3 object prefixes | ADR-073 §Decision-2 | `s3://athanor-backups/<consumer>/` | Proposed (ADR-073) |
| S3 endpoint | ADR-073 §Decision-3 | UNDECIDED — both in-use values suspect, live verification required | Blocked on live read |
| Backup destinations | ADR-073 §Decision-4 | `athanor.io/rustfs-backup: "bucket-sync"` + `destinationPath: s3://athanor-backups/<consumer>/` | Proposed (observed in forgejo) |
| ExternalSecret naming | `external-secrets-contract.md` (ADR-088) | `<app>-<responsibility>`; `metadata.name == spec.target.name`; responsibility from the closed vocabulary | Accepted (ADR-088) |
| DNS / FQDN | `dns-subdomains.md` | `<service>.homelab.local`, wildcard → Cilium LB | Accepted |
| Manifest layout | `kustomize-overlays.md` (ADR-072) | `base/` shape, overlays instance-only | Accepted |
| Manifest filenames | `file-naming.md` | Kind-to-Kebab | Accepted |
| Host storage paths | ADR-073 §Decision-5 | Explicit in values; chart defaults accepted while version pinned | Proposed |
