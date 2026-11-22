# T3 handoff — local gates

- scripts/validate-kustomize.sh apps/miniflux/base apps/miniflux/production: PASS 2 / FAIL 0.
- scripts/validate-kubeconform.sh apps/miniflux: 16 resources, 16 valid, 0 invalid.
- bash scripts/check-values-subset.sh apps: 31 releases, 0 NEVER-key hits.
- git diff --check: clean. scripts/check-odd-plan.sh: PASS.
- Live post-merge proof is pending until this PR is reviewed and merged; Flux is GitOps-only.
