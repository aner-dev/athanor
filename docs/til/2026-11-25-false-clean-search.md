# A truncated search is not a completed search

## Context

Writing a binding convention about CNPG identity labels, I needed to know which
`Cluster` manifests declare `athanor.io/db-engine`. The measurement was one
command:

```bash
rg -n 'db-engine' apps/ infrastructure/ --glob '!*commented*' | head -12
```

The output showed `linkding`, `miniflux` and the CCNP. It did not show `forgejo`.
So I concluded `forgejo` and `atuin` lacked the label, wrote that conclusion into
`docs/conventions/kinds/cluster.md` §4 as "measured drift", and told the worker
that had claimed otherwise that its reading was wrong.

## Surprise

`forgejo` declares both labels, at
`apps/forgejo/base/storage/database-postgres.yaml:38-41`, since commit `bbdddfcc8`
(2026-11-24). The CCNP file alone emitted eight matching lines; `head -12` cut the
stream before forgejo's line was reached. The transcript was **indistinguishable
from a genuinely clean result** — the file that mattered simply never appeared, and
nothing in the output said "there were more matches than this".

The live cluster settled it in one read:

```bash
kubectl get pods -A -l athanor.io/db-engine=postgresql
forgejo/forgejo-db-1    postgresql   requires-s3=true
miniflux/miniflux-db-1  postgresql   requires-s3=true
```

Two errors compounded. The truncation was mine. The second was the same afternoon:
`rg -rn 'db-engine' apps/forgejo/` printed `athanor.io/n: "postgresql"` — because
`-r` in `rg` is `--replace`, not "recursive", so every match was rewritten to `n`.
Recursion is already the default. A flag that looks like a familiar one and means
something else produces confident garbage.

## Next time

- **Bound with counts, never with truncation.** `rg -c` and `rg -l | wc -l` keep
  the completeness signal; `| head -N` destroys it. If the number of matches
  matters, print the number.
- **A negative finding cites its coverage**: the command, the count, and the paths
  searched. "No matches" without those is not a finding.
- **Before asserting "X lacks Y", print X.** Target the exact file, no globs, no
  `head`.
- **`rg -r` is `--replace`.** Reach for `-n`/`-l`/`-c`; recursion is implicit.
- **When a rule already exists and was skipped, more prose is not the fix.** The
  rule ("never call a search clean without proving the searcher matches") was
  already in `AGENTS.md` and in context. What changed behaviour was naming the
  output defect (`false clean`, `docs/conventions/ubiquitous-language.md`) and
  replacing the output shape that could hide it.
