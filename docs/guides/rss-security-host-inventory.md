# RSS security host inventory (Arch / Artix / pacman)

This guide defines the host-side input for the security advisory pipeline. It is a design contract, not an execution permit: no package upgrade, reboot or service restart is authorized here.

## Scope

| Environment | Today | Target | Package manager | Policy |
| --- | --- | --- | --- | --- |
| Workstation / Linux host | Artix | Arch | `pacman` | read-only inventory, version matching, human-approved remediation |
| Homelab GitOps | `forgejo/main` | unchanged | manifests / image pins | declared-version matching, no live mutation in pre-merge lanes |

Do not assume Arch package names or versions map 1:1 to Artix. Record the distro for every host entry and treat Artix package state as authoritative only for that host.

## Sources

- Arch Linux Security Advisories Atom feed: <https://security.archlinux.org/advisory/feed.atom>
- Arch advisories page: <https://security.archlinux.org/advisory>
- Artix: no dedicated official security-advisory RSS/Atom feed was verified. Use pacman-native polling and do not invent a feed path.
- GitOps declared versions: HelmRelease values, image tags/digests, CNPG/controller versions, `mise.toml` pins.

## Read-only host commands

```sh
# installed packages and versions
pacman -Q

# pending upgrades (no root, no mutation)
pacman -Qu
checkupdates

# details for one package
pacman -Qi <package>

# reverse dependency view
pactree -r <package>
```

Rules:

- no `pacman -Syu`, `-S`, `-R`, `--noconfirm` or cache pruning in an agent flow;
- no root token, keyring or credential is needed for the inventory commands;
- capture output as data, hash the snapshot, never paste secrets or private config into reports;
- a failed command is `unknown`, not `not affected`.

## Inventory SSOT

Create `docs/inventory/rss-watch-targets.yaml` when ODD B starts. Shape:

```yaml
version: 1
hosts:
  - id: workstation
    distro: arch            # or artix, explicitly
    package_manager: pacman
    packages:
      linux: "6.x.y"
      nginx: "1.x.y"
      podman: "5.x.y"
    collected_at: "2026-11-23T00:00:00Z"
    evidence: "pacman -Q snapshot, sha256:<prefix>"

repo:
  declared_versions:
    cilium: "1.x"
    envoy: "1.x"
    forgejo: "17.x"
    postgres: "17.x"
    miniflux: "2.3.5"
```

`evidence` stores a digest and command name, not raw credential material. `collected_at` prevents stale snapshots from being treated as live truth.

## Matching workflow

1. Ingest advisories from the Arch Atom feed and other official sources into Miniflux category `security_advisories`.
2. Normalize each advisory to `{id, package, affected_range, fixed_version, severity, date, url}`.
3. Match against:
   - host package versions from the pacman snapshot;
   - repo declared versions from manifests and pins.
4. Classify:

| Class | Meaning |
| --- | --- |
| `affected` | Installed/declared version is in the affected range and a fixed version exists. |
| `possible` | Package is present but version evidence is stale or ambiguous. |
| `not_affected` | Package absent or version clearly outside the affected range. |
| `unknown` | Product mapping missing or advisory cannot be parsed. |

5. Enrich with an agent: impact summary, affected paths, exact read-only verification commands and proposed remediation.
6. Open a draft issue or PR in the `homelab` repo with evidence and a human gate. Never apply the remediation.

## Alert routing

Reuse the existing ntfy standard; no new topic is created by this design.

| Case | Topic | Priority |
| --- | --- | --- |
| Generic CVE / security advisory | `athanor-system` | 3 |
| Kernel / infrastructure advisory | `athanor-system` | 3 |
| App-specific advisory | `athanor-services` | 2 |
| KEV / exploited / critical | `athanor-critical` | 5 |

A standing agent publisher would create a new producer class governed by ADR-071/ADR-126 and require a separate ADR. Until then, alerts are published through an approved action, not by a permanent agent credential.

## Failure rules

- Unreachable advisory feed: report degraded, not "no vulnerabilities".
- Unparseable advisory: `unknown`, never `not_affected`.
- Stale inventory older than the agreed freshness window: `possible`, never `affected` with high confidence.
- Artix host matched against an Arch advisory: require explicit package-name equivalence before classification; otherwise `possible`.

## Validation gates for ODD B

- Fixture advisories: affected, fixed, ambiguous and unrelated packages.
- Deterministic matcher tests before any LLM enrichment.
- No false `not_affected` for missing version data.
- Dry-run report with no issue/PR creation.
- Separate human approval step before publishing or opening artifacts.
