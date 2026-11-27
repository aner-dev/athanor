# External Secrets Operator

Payload **shape** is declared in [`contracts/contract.yaml`](../../../../../contracts/contract.yaml) and specified by [`docs/conventions/external-secrets-contract.md`](../../../../../docs/conventions/external-secrets-contract.md) (ADR-088). Never hand-edit a target name or a `remoteRef.key`: change the contract, run `mise run bao:converge`, land the manifest, and let `mise run bao:audit` check it.
