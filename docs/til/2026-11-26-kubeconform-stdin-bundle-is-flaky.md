# `validate-kubeconform.sh` was red on a byte-identical tree — and the cause was not stdin

## Context

`scripts/validate-kubeconform.sh` is one of the L1–L4 checks every PR body must quote, so a red
run reads as "this change broke a manifest". During a values-only slice it exited 1 while
`validate-kustomize.sh` passed on the same tree.

## Surprise

The failure was not in the manifests. It reproduced on the **unmodified base**:

```
stdin - ConfigMap jellyfin-plugin-seed failed validation:
  error unmarshalling resource: error converting YAML to JSON:
  yaml: line 418: did not find expected key
```

and it always named **jellyfin** resources, while the script's own second phase — which validates
each overlay separately — reported `FAIL overlays: 0 | PASS overlays: 293`. Everything passed on
its own; only the concatenation failed.

The first write-up of this TIL said the fix was "sort the `find` traversal and pass the bundle as
a file argument instead of stdin". **Both halves were wrong, and the second one was measurably
wrong**: passing the same concatenation as a file argument changes nothing, because it is the
*concatenation*, not stdin, that a line-based splitter cannot survive. Sorting does not remove the
failure either — it only makes it deterministic, which for a gate people quote is worse than a
flake.

## The actual mechanism

The script joined all 293 rendered overlays into one stream with `\n---\n` between them and handed
that stream to kubeconform, whose scanner splits documents **line by line**. `jellyfin-plugin-seed`
carries a ~7,500-line blob inside a block scalar; wherever the previous document ends up relative
to that blob, the split lands in the middle of a document, and the resulting parse error is then
reported against whatever documents FOLLOW the cut. That is why the blamed resources were jellyfin
while the culprit was a boundary, and why the blamed line moved between runs (418, 361, 245, 653,
194) with an unchanged tree.

`yq eval-all` parses both bundles without complaint: the stream is valid YAML. The bug is in the
**naive document splitter**, not in the YAML.

## The fix that landed

One file per overlay, validated in a **single** kubeconform invocation
(`kubeconform "${FLAGS[@]}" "${files[@]}"`). Each document tree stays intact, attribution is exact
per file, and there is no cross-overlay boundary to cut. Same cost as before: one kubeconform
process, 293 files instead of one.

```
before: Summary: 2757 resources … Valid: 2530, Invalid: 0, Errors: 4   → FAIL
after:  Summary: 2757 resources in 293 files - Valid: 2534, Invalid: 0, Errors: 0 → PASS
scoped (apps/media), unchanged either way: Valid: 401, Errors: 0 → PASS 81 overlays
five consecutive full runs: exit 0, identical output
```

## What to do next time

- A red `validate-kubeconform.sh` on a tree you did not touch is still **not evidence** — but now
  it is not expected either. Five consecutive runs are green on an unchanged tree.
- When two phases of one validator disagree, **the phase that isolates is right and the phase that
  aggregates is suspect**. `FAIL overlays: 0` next to `Errors: 4` is a contradiction, not a nuance.
- Never hand a generated multi-document bundle of *unrelated* renders to a line-based splitter.
  Files, one per source. Stdin was a red herring; the aggregation was the defect.
- Passing a file argument instead of stdin is still better hygiene (it names the file in errors and
  keeps boundaries visible) — it just was not the fix here. Say which one you changed, and prove it
  by effect rather than by reading the code.
