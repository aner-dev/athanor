# T3 handoff — local L1-L4 gates

- `scripts/validate-kustomize.sh apps/miniflux/base apps/miniflux/production`: PASS 2 / FAIL 0.
- `scripts/validate-kubeconform.sh apps/miniflux`: 16 resources, 16 valid, 0 invalid.
- `bash scripts/check-values-subset.sh apps`: 30 app-template HelmReleases scanned, 0 NEVER-key hits.
- `scripts/check-namespaces.sh`: PASS (39 namespaces, zone enum + capability allowlist + selector cross-reference + k8s prefix).
- `scripts/check-label-taxonomy.sh`: PASS (34 keys, 39 namespaces with network-zone).
- `scripts/check-scrape-labels.sh`: first FAIL for the new chart-owned Service binding; fixed by allowlist entry with reason/owner/expiry 2027-03-31; rerun PASS with 16 pre-existing UNKNOWNs.
- Forbidden scan `networkpolicies|toFQDNs|external-gateway` over `apps/miniflux`: no hits.
- `git diff --check`: clean. No secret values in files (names only).
- `mise run testing:contract`: P1/P2 PASS, P3-P7 SKIP, verdict INCOMPLETE because no cluster lane was declared; not a PASS.
- `mise run testing:workload`: PASS 7 existing plans (shape only); no new testing-plan.md authored here.
- `flux check --pre`: prerequisites OK (CLI upgrade notice only).
- k3d/push blocked: Forgejo SSH unreachable, so Flux cannot bootstrap from the slice branch.
