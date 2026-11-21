# ODD: jellyfin-render-yaml — unblock the L2+L3 render GATE

Status: Active (Date: 2026-11-21)
Branch `fix/jellyfin-render-yaml` (worktree `homelab.fix-jellyfin-render-yaml`)
Lane: L2-L3 local (render + kubeconform reproduction; no k3d or live cluster)
Base: forgejo/main ac4cfbb19ed1f3de54c8bc47372b5ae2d5754d51
TDD: on (deterministic local render reproduction before the fix)
Delegation: inline parent (bounded manifest fix; explorer evidence from a separate lane)
Risk: item 3 (the Jellyfin seed ConfigMap shape is consumed by the init container and by the base-wide render gate; independent verifier required)

Header: repair the base Jellyfin plugin-seed ConfigMap so the base-wide L2+L3 render GATE stops failing on manifests unrelated to PR #781, then merge the fix and let #781 land.

## Specs

- **S1:** "No, no hagas un review con request changes, ejecuta un round de todos esos fixes y repuchea el código. Luego vigila con CI y merchea. Así marcheamos todo el código fixiado y refinado según tu criterio y gaps que encontraste."
- **S2:** "Arreglar base y mergear"
- **S3:** "stdin - ConfigMap jellyfin-plugin-seed failed validation: error unmarshalling resource: error converting YAML to JSON: yaml: line 5203: did not find expected key"
- **S4:** "stdin - RecurringJob jellyfin-daily-snapshot failed validation: error unmarshalling resource: error converting YAML to JSON: yaml: line 3: mapping values are not allowed in this context"
- **S5:** "stdin - ConfigMap jellyfin-plugin-seed failed validation: error unmarshalling resource: error converting YAML to JSON: yaml: line 4071: did not find expected key"

## Tasks

- [x] T1 Establish the local `validate-render-once` baseline and trace CI error attribution (S3-S5) Route: inline Commit: this round (odd/tasks/jellyfin-render-yaml.md)
- [x] T2 Minimal ConfigMap/init-container fix and focused render check (S2-S5) Route: inline + render gate Commit: this round (apps/media/jellyfin/base/provisioning/sso-auth_6.1.0.0.zip.b64)
- [ ] T3 Independent verification of risk item 3 (S2,S3) Route: gentle-ai-verify Commit: pending
- [ ] T4 Signed commit, push, PR with template, CI green, merge base fix (S1-S2) Route: inline + gt CLI Commit: pending
- [ ] T5 Re-check PR #781 CI on the advanced base and merge it (S1-S2) Route: inline + gt CLI Commit: pending

## Log

- L1: user verbatim 2026-11-21: "No, no hagas un review con request changes, ejecuta un round de todos esos fixes y repuchea el código. Luego vigila con CI y merchea. Así marcheamos todo el código fixiado y refinado según tu criterio y gaps que encontraste."
- L2: user selection 2026-11-21: "Arreglar base y mergear" — authorized a separate lane to fix the unrelated base YAML, rerun CI and merge PR #781 once green.
- L3: Explorer evidence. `apps/media/jellyfin/base/kustomization.yaml:54-58` feeds `provisioning/sso-auth_6.1.0.0.zip.b64` into `configMapGenerator.files`; the file is 7,547 lines of 80-column base64 (`apps/media/jellyfin/base/provisioning/sso-auth_6.1.0.0.zip.b64:1-7547`) and therefore lands in ConfigMap `data`, not `binaryData`. `apps/media/jellyfin/base/helm-release.yaml:160-170` decodes that text path in the seed init container. `scripts/validate-render-once.sh:179-183` appends all overlays into one bundle separated by `\n---\n`, so the huge literal block shifts offsets and the failure is attributed to whatever document follows (plugin-seed ConfigMap or adjacent Jellyfin RecurringJobs).
- L4: CI history. Run 1325 failed on plugin-seed line 5203; run 1326 failed on RecurringJobs lines 3/2; rerun attempt 1/2 failed again on plugin-seed line 4071. PR #781 touches none of those files. MAX_FIX_ATTEMPTS=2 reached; no third rerun was attempted and no merge with a red GATE was performed.
- L5: T1/T2 evidence. Full `validate-render-once.sh` PASSED locally both on this base and on PR #781 head (2546 resources, 2333 valid, 0 errors), so the CI failure could not be reproduced locally and is order/environment dependent. The concrete robustness defect is the 7,546-line base64 literal in the seed ConfigMap. RED observed first: new `tests/scripts/test-jellyfin-seed-b64.py` failed with 7545 embedded newlines. Reflowed the same bytes to one line, corrected the misleading `binaryData`/ZIP-path comments in `kustomization.yaml` and `helm-release.yaml`, and confirmed decoded sha256 `6311d6b1…64cd00` plus ZIP CRC are unchanged. GREEN: seed test OK; focused Jellyfin overlay 13/13 valid; full gate 272 overlays / 2546 resources / 0 errors; `git diff --check` rc 0.
