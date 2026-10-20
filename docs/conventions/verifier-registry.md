# Verifier registry

One row per contract: which document states the rule, which script checks it,
what class of evidence the script produces, whether it gates or only signals,
and - the part that matters most - **what it cannot prove**.

A verifier that does not state its blind spot is a verifier whose PASS will
be over-read. Every row below therefore ends with the failure mode it does
NOT catch. When you need that evidence, the answer is a behavioural check
against the live cluster, not a stronger static script.

## Evidence classes

| Class | Meaning | Needs a cluster? |
|-------|---------|-------------------|
| `static` | The rule is fully decidable from the repo. | no |
| `static-with-unknowns` | The rule is decidable for repo-owned objects; chart-owned objects produce an `UNKNOWN` verdict that must be allowlisted. | no |
| `behavioral` | The rule is about what the running system does. | yes |

`static-with-unknowns` is not `static` with a softer edge. Its UNKNOWN
verdicts fail the gate unless they are registered in
[`tests/observability/unknown-allowlist.yaml`](../../tests/observability/unknown-allowlist.yaml)
with an owner and an expiry, and an expired entry fails.

## The registry

| Contract | Verifier | Evidence class | Gate/Signal | What it cannot prove |
|----------|----------|----------------|-------------|----------------------|
| [ADR-053 / ADR-055](../adr/053-adr-lifecycle-standard.md) — ADR lifecycle and governance | `scripts/check-adr.sh` | `static` | **Gate** (conditional: when `docs/adr/` changed) | That an ADR's *content* is true. It checks the status vocabulary, the one-status rule, bidirectional supersession links, filename/number agreement, number uniqueness and INDEX consistency - nothing about whether the decision it records was the right one. |
| [labels-taxonomy.md](../guides/labels-taxonomy.md) — closed world of label keys | `scripts/check-label-taxonomy.sh` | `static` | **Gate** | That a label is *used* correctly. It proves every key has a row, every enforced-policy key has a consumer, retired keys have no live use and every namespace carries a zone. It cannot prove the consuming selector selects what it was meant to. |
| [namespace-label-contract.md](../guides/namespace-label-contract.md) — namespace labels and zones | `scripts/check-namespaces.sh` | `static` | **Gate** | That the capability labels a namespace declares are load-bearing at runtime. It proves the enum, the capability allowlist, that no long-form selector points at a label nobody declares, and that the non-canonical short form is absent. It cannot prove the CNP that consumes them admits what it should. |
| [testing-and-validation.md](../guides/testing-and-validation.md) — every rendered kind has a vendored schema | `scripts/check-schema-coverage.sh` | `static` | **Signal** | That the schema is *correct*. It proves a vendored schema file exists for every rendered (group, kind, version), so kubeconform cannot silently fall back to a remote fetch. It cannot prove the schema matches the live CRD - a stale vendored schema passes. |
| [scrape-contract.md](scrape-contract.md) — four-layer scrape binding, lane labels, probe targets | `scripts/check-scrape-labels.sh` | `static-with-unknowns` | **Gate** | That anything is up, scraped, or received. It proves the discovery selectors match, that every lane label resolves to exactly its lane, and that a scrape's selector and endpoint port names agree with an in-repo Service. It cannot prove a chart-owned Service actually publishes the port name the scrape expects (UNKNOWN), nor that any target is alive. |
| [scrape-contract.md](scrape-contract.md) §4 — the inventory is the SSOT, and every job has a down rule | `scripts/check-vmrules.sh` | `static` | **Gate** | That the alert fires. It proves absence semantics survive (`up == 0` never appears without an `absent()` arm), that the alertgroup enum is closed, that alert names are unique across files, and that every inventory job has a down rule. It cannot prove the rule is evaluated, reaches the notifier, or that anyone reads it. |
| [tests/observability/expected-targets.yaml](../../tests/observability/expected-targets.yaml) — the inventory parses and is well-formed | `scripts/expected_targets.py` | `static` | **Gate** (via `check-vmrules.sh` and `check-scrape-labels.sh`) | That the inventory is *correct*. It proves the file parses under the flat-subset schema, that no key is missing or unknown, that the enums hold and that job labels are unique. It cannot prove the list matches reality - only the behavioural diff against `vmagent /targets` can. |

## The behavioural gap

Everything above is static. None of it can answer the two questions that
actually mattered while the plane was dark:

- is the target up, and
- did the data arrive.

Those need the live cluster:

| Question | How it is answered | Where |
|----------|--------------------|-------|
| Which jobs resolve zero targets? | `vmagent /targets` diffed against the inventory | `scripts/check-vmrules.sh` cannot; the diff is manual/L6, see `docs/guides/testing-and-validation.md` |
| Is a target alive and scraped? | `up{job="X"}` | PromQL against the live VMSingle |
| Did an alert fire and reach the notifier? | `vmalert` `/api/v1/rules` + Alertmanager | live |
| Is the pipeline draining? | `vm_persistentqueue_bytes_pending` | live |

Until the branch lands on `main`, Flux reconciles `main` only, so the
behavioural column is unanswerable for branch content. The strongest
pre-merge substitute is `kubectl apply --dry-run=server` (server-side
admission of every rendered object) - it catches admission failures, and it
proves nothing about behaviour.

## Rules for adding a verifier

1. One contract, one verifier. If a script checks two unrelated contracts,
   split it.
2. Every row states its blind spot. A verifier without a blind-spot column
   is incomplete, not fine.
3. A new gate goes into `.forgejo/workflows/pr-gate.yaml` with the same
   rigour as an existing one - no cluster access, no `flux diff`, no apply.
4. A new `static-with-unknowns` verifier ships its allowlist in the same
   commit, or it ships empty and every UNKNOWN fails. An allowlist that is
   added later is a lie of omission.
5. A behavioural verifier is documented in
   [testing-and-validation.md](../guides/testing-and-validation.md) with its
   status (`planned` until it has proven itself), and it never runs in CI.
