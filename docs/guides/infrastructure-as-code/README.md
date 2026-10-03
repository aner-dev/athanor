# Infrastructure-as-Code Structure Standard

## Tofu layout: separate data, transformation, and resources

`base/main.tf` should read as the overall logic at a glance. Split by role:

- `variables.tf` / `terraform.tfvars`: the data — the "what" (e.g. the list of apps and their environments).
- `locals.tf`: the transformation — the logic that turns lists into maps.
- `main.tf`: the resources — the "how."

If the resource blocks in `main.tf` show the relationship between Auth Backend,
Policy, and Role without scrolling through locals, the layout has low cognitive
friction. As the codebase grows, this separation keeps `main.tf` from becoming
a wall of text.

## ESO scope: per-app secrets by default

Using one `ClusterExternalSecret` to manage all apps gives the ESO controller's
Vault identity a policy like `path "secret/data/apps/*"`. If that pod is
compromised, every app secret is readable — the "God Token" problem. Loose
`namespaceSelectors` can also push a database password into a namespace where
it does not belong.

Conclusion: stay with per-app `ExternalSecret` for applications. Use
`ClusterExternalSecret` only for shared utilities.

## Valid uses of ClusterExternalSecret

It solves the global-infrastructure problem, not the application-secret problem:

- **Global image pull secrets:** one broadcast instead of per-namespace copies
  (e.g. a private Harbor registry per ADR-008).
- **Global TLS certificates:** a wildcard cert every ingress-adjacent namespace needs.
- **Platform tooling:** shared agents/sidecars needing the same API key everywhere.
