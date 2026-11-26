# `validate-kubeconform.sh` is red half the time on a byte-identical tree

## Context

`scripts/validate-kubeconform.sh` is one of the L1–L4 checks every PR body must
quote, so a red run reads as "this change broke a manifest". During a values-only
slice it exited 1 while `validate-kustomize.sh` passed 4/4 on the same tree.

## Surprise

The failure is not in the manifests. It reproduces on the **unmodified base**:

```
stdin - ConfigMap jellyfin-plugin-seed failed validation:
  error unmarshalling resource: error converting YAML to JSON:
  yaml: line 418: did not find expected key
```

Two independent causes stack up:

1. The script pipes the whole bundle into kubeconform's **stdin**
   (`kubeconform … < "$BUNDLE"`) instead of passing it as a file argument.
2. The bundle is assembled from a `find` traversal whose **order is not sorted**,
   so document order changes between runs.

The `jellyfin-plugin-seed` ConfigMap carries a ~7,547-line base64 blob; when the
unsorted traversal lands it across a stream boundary, the YAML stream gets cut at
an arbitrary line and the parse fails. Proven by feeding a **byte-identical** base
bundle to the same kubeconform: the stdin path failed 5 of 8 runs (at lines 361,
245, 653, 194), while the file-argument path passed 4 of 4 with the same
`Valid: 2528, Errors: 0`.

## What to do next time

- A red `validate-kubeconform.sh` on a tree you did not touch is **not evidence**.
  Re-run it with the bundle passed as a file argument before believing it, and say
  which path you used.
- The fix is two lines in the script: sort the `find` traversal, and pass
  `"$BUNDLE"` as an argument rather than redirecting it into stdin. Until that
  lands, every PR in the repo inherits a ~50% chance of a non-reproducible red.
- Prefer file arguments over stdin for any validator fed a generated multi-document
  bundle. Stdin hides document boundaries from both the YAML parser and the reader
  of the error message.
