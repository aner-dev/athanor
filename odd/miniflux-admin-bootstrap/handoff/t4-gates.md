# T4 handoff — gates

- validate-secrets-contract: PASS (0 errors, 0 warnings).
- bao:audit --contract contracts/contract.yaml: PASS (0 errors, 0 warnings).
- validate-kustomize: PASS 2/0. validate-kubeconform: 20 resources, 20 valid.
- check-values-subset: OK (32 releases, 0 NEVER-key hits).
- check-odd-plan: PASS. git diff --check: clean.
- Live post-merge proof pending: users > 0 and UI authenticated.
