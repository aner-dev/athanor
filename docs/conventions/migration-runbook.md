# Chart Migration Runbook

Use for every chart version bump (operator or app). And yes, this file itself is the improvement: one reusable procedure instead of tribal knowledge per migration.

## Steps

1. Discover: `crane ls <oci-url> | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail` for the latest. Crane discovers, never decides.
2. Verify truth: `helm show chart <oci-url> --version <pin>` for `appVersion`, plus the upstream changelog for breaking notes.
3. Diff values: `diff <(helm show values ... --version <old>) <(helm show values ... --version <new>)`. Additive defaults are safe; removed or renamed keys need manifest changes first.
4. Pin exact: quoted semver in the sibling source file (`repository-oci.yaml` tag or `HelmRepository` version), never floating.
5. Pilot order: controllers before workloads that depend on their CRDs.
6. Rollback: revert the pin and let Flux reconcile. Record the previous pin in the commit message.

## Live Verify (user shell, never blind in CI)

- Operator deployment image matches the new `appVersion`.
- Owned CRs Ready (`kubectl get cluster -A`, plus app health).
- If the migration touches backups: trigger one manual backup and confirm it lands in the object store.
