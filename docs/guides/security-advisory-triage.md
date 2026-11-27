# Security advisory triage (deterministic, human-gated)

Operator guide for the ODD B advisory pipeline. It is read-only: no package
upgrade, reboot, service restart, cluster mutation, issue/PR creation or ntfy
publication is authorized by this flow.

## Inputs

- Advisory input: Arch Linux Security Advisories Atom, from `--input FILE` or
  stdin. The script never fetches a feed itself.
- Inventory SSOT: `docs/inventory/rss-watch-targets.yaml` (override with
  `--inventory`). It vendors Artix host package versions from read-only
  `pacman -Q` / `pacman -Qu` / `checkupdates` commands and GitOps declared
  versions from manifest pins. Evidence stores command names plus a digest
  placeholder only; never paste raw snapshots, tokens or private config. The
  current digest field is `sha256:not-supplied` because no snapshot digest was
  supplied with the parent evidence — refresh it from a real read-only snapshot
  before treating the inventory as measured truth.
- Artix is explicit: `arch_equivalence: false` and
  `arch_equivalence_status: ambiguous` apply to every listed Artix package.
  No Arch→Artix package mapping is claimed.

## Run

```sh
python3 scripts/security-advisory-triage.py --input advisory.atom
python3 scripts/security-advisory-triage.py --input advisory.atom --report /tmp/security-draft.md
python3 scripts/security-advisory-triage.py --inventory docs/inventory/rss-watch-targets.yaml --now 2026-11-23T00:00:00Z < advisory.atom
```

JSON goes to stdout. A Markdown draft is created **only** when `--report PATH`
is passed; without it the run is a dry run with no artifact. `--now` fixes the
deterministic freshness check (default: current UTC; window: 30 days).

Each advisory normalizes to `{id, package, affected_range, fixed_version,
severity, date, url}` **before any LLM enrichment**. The script itself performs
no enrichment and invokes no LLM. Deterministic matching then classifies:

| Class | Meaning |
| --- | --- |
| `affected` | Vendored host/repo version is inside the affected range with an unambiguous exact version comparison. |
| `possible` | Package is present but Artix/Arch equivalence is unverified, version evidence is missing/non-exact, or the inventory is stale. |
| `not_affected` | Package is absent from the vendored watch inventory or its exact version is clearly outside the range. Not a claim about unwatched systems. |
| `unknown` | Advisory cannot be parsed or has no usable range/fixed version. |

Missing version data, stale inventory, unparseable advisories and Artix/Arch
ambiguity never produce `not_affected`; they produce `possible` or `unknown`
with an explicit reason. A failed read is degraded input, not "no
vulnerabilities".

## Human gate and alert standard

The draft carries this line verbatim:

`HUMAN GATE: NO ISSUE, PR, NTFY PUBLICATION OR REMEDIATION HAS BEEN CREATED.`

It also lists proposed **read-only** verification commands (for example
`pacman -Qi <package>` and `git grep`). Remediation is not proposed or executed
by the script. A human must separately approve any issue/PR, publication or
change.

ntfy routing is **metadata only** and reuses the existing standard: no new
topic, no standing publisher, no publication from this script.

| Case | Topic | Priority |
| --- | --- | --- |
| Generic / kernel / infrastructure | `athanor-system` | 3 |
| App-specific | `athanor-services` | 2 |
| KEV / exploited / critical | `athanor-critical` | 5 |

**S5 verdict:** no new alert policy, ADR or architectural change is required
for this deterministic, read-only slice. ADR-071 and ADR-126 remain
authoritative. A standing agent publisher, an autonomous consumer that acts on
alerts, or any credential-bearing publication lane would need a separate ADR
under that standard before it exists.

## Validation

```sh
python3 tests/scripts/test-security-advisory-triage.py
python3 -m py_compile scripts/security-advisory-triage.py tests/scripts/test-security-advisory-triage.py
git diff --check
```
