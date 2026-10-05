---
name: values-review
description: "Trigger: review chart values, values verdict table, what does this key do, verify values against schema. Render per-key verdicts for any Helm chart values against repo SSOTs."
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
---

# Values Review

## Activation Contract

Apply when authoring or auditing any Helm `values:` block (native chart or app-template subset). Output is a verdict table, never the manifest itself — the manifest belongs to `helmrelease-baseline` or `app-template-workload`, which index this skill.

## Hard Rules

- **Every key considered gets a row.** No silent keys. Keys read but left at default still earn a `default OK` row — omission from the table means unexamined, never "obviously fine".
- **Verify against the schema**, never memory: `helm show values` at the pinned version for defaults, `values.schema.json` when the file exceeds ~150 lines, chart docs for unknown options.
- **Cross-check repo SSOTs:** identity keys against ADR-045 (Kustomize owns identity — values must not duplicate it); storage classes against `storage-classes.yaml` (bare names that match nothing are bugs); scrape keys against taxonomy v4; security defaults against the kept kube-linter checks.
- **Cite or admit:** every `set` / `keep-enabled` verdict names its source (schema default, chart docs, SSOT file). No source = say so in the Reason, never invent one.

## Decision Gates

| Situation | Verdict |
|---|---|
| Key at a sane default, nothing to change | `default OK` |
| Non-default value required | `set (value + why)` |
| Enabled feature the stack needs (metrics, probes) | `keep-enabled deliberately` |
| Empty on purpose (identity via Kustomize, unset placement) | `leave empty deliberately` |
| Key unused by this workload | `omit` |
| Key the chart lacks at this version | `drop (schema rejects it)` |

## Execution Steps

1. Fetch chart truth once (`helm show values` at the pin; schema when large).
2. Walk every key set or considered; assign exactly one closed verdict with a one-line reason.
3. Run the SSOT cross-checks (identity, storage, scrape, security).
4. Hand violations to the owning track (manifest fix, taxonomy row, or follow-up) — this skill reports, it does not redesign.

## Output Contract

Return the table only:

| Key | Verdict | Reason |
|---|---|---|
| `metrics.enabled` | keep-enabled deliberately | scrape endpoint for VM (schema default true) |

Plus: schema version checked, SSOT files consulted, and any key whose verdict is uncertain flagged as such.

## References

- `helmrelease-baseline` skill — envelope authority, indexes this skill for `values:`.
- `app-template-workload` skill — subset authority for chartless apps, indexes this skill.
- ADR-065 (runtime lookup, no vendoring), ADR-045 (identity SSOT), taxonomy v4 (scrape keys).
