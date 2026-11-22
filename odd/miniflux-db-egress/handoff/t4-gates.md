# T4 handoff — local gates

- validate-kustomize: PASS 2 / FAIL 0.
- validate-kubeconform: 16 resources, 16 valid, 0 invalid.
- check-namespaces and check-label-taxonomy: PASS.
- check-odd-plan: PASS. git diff --check: clean.
- In-cluster cilium-dbg preflight validate-cnp will run on the live post-merge probe; no k3d cluster created.
