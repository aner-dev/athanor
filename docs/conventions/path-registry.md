# Path Families Registry

Mutable index of every standardized path family in this repo. Normative rules
live in each family's convention doc (or ADR); this file is only the registry.
Established by ADR-073. When a deployment introduces a NEW path family, add
its convention doc and register it here — no ADR amendment needed.

| Family | Convention | Rule (one line) | Status |
| :--- | :--- | :--- | :--- |
| Vault secret paths | ADR-007 | `apps/<app>/<env>`, ServiceAccount `<app>-sa` | Accepted (examples use retired layout; rule stands) |
| S3 buckets | ADR-047 | 4 buckets: `athanor-backups`, `athanor-vault`, `athanor-media`, `athanor-public` | Accepted |
| S3 object prefixes | ADR-073 §Decision-2 | `s3://athanor-backups/<consumer>/` | Proposed (ADR-073) |
| S3 endpoint | ADR-073 §Decision-3 | UNDECIDED — both in-use values suspect, live verification required | Blocked on live read |
| Backup destinations | ADR-073 §Decision-4 | `athanor.io/rustfs-backup: "bucket-sync"` + `destinationPath: s3://athanor-backups/<consumer>/` | Proposed (observed in forgejo) |
| ExternalSecret naming | _undocumented_ | Owner to document (files not opened per secrets boundary) | Debt |
| DNS / FQDN | `dns-subdomains.md` | `<service>.homelab.local`, wildcard → Cilium LB | Accepted |
| Manifest layout | `kustomize-overlays.md` (ADR-072) | `base/` shape, overlays instance-only | Accepted |
| Manifest filenames | `file-naming.md` | Kind-to-Kebab | Accepted |
| Host storage paths | ADR-073 §Decision-5 | Explicit in values; chart defaults accepted while version pinned | Proposed |
