# An open ADR PR will collide on its number, and `check-adr` only sees it with `--base`

## Context

`docs/adr/126-alert-plane-agent-consumer-legitimacy.md` was opened as ADR-125 —
"the next free number" at the time. While the PR sat in review waiting for a
Forgejo outage to clear, PR #470 merged `125-stateless-opentofu-for-openbao.md`
into `main`.

## Surprise

Running `scripts/check-adr.sh` inside the branch said `PASS: all 7 checks hold`.
Running it with the base said:

```
[7] base-collision: docs/adr/125-alert-plane-agent-consumer-legitimacy.md reuses
NNN 125, which forgejo/main already allocates to 125-stateless-opentofu-for-openbao.md
```

So the check that matters is the one with `--base`, and **nothing warns you
earlier**: the ADR lint job in `.forgejo/workflows/pr-gate.yaml` is conditional on
`docs/adr/` changing in *that* PR, so it stays silent until the colliding PR's own
run — and by then the branch may be behind a long queue. This is not a one-off:
`main` already carried `7ba68b17 merge(forgejo/main): catch up post-#434, INDEX
union 120-124 + 125`, another lane having paid the same toll by hand.

The repair has four parts, and the order is what makes it cheap:

1. `git mv` the file to the next free number, fix the `# ADR-NNN:` title line,
   fix the INDEX row (number **and** link), leave the row in its domain table.
2. `git merge forgejo/main` — **not** a rebase: the branch is pushed, so it is
   shared, and `docs/conventions/update-strategy.md` rule 4 allows rewriting only
   an unpushed private branch. `docs/adr/INDEX.md` resolves as a union of both
   rows.
3. Re-run `check-adr.sh --base forgejo/main` and
   `check-base-integrity.sh --base forgejo/main --all` on the merged tree.
4. Update the **PR title** as well as the body: with `--no-ff` the PR title
   becomes the merge subject, so a stale `ADR-125` would land in `main`'s history
   even after the file was fixed.

## What to do next time

- Run `scripts/check-adr.sh --base forgejo/main` before **every** push of an ADR
  branch, not just at the end. Without `--base` it cannot see the collision you
  are about to create.
- Treat the ADR number as a claim on a shared namespace with no reservation: pick
  it as late as possible, and expect to renumber once if the PR waits.
- Do not rename the pushed branch to match. `docs/adr-125-…` may legitimately
  carry ADR-126; say so in the PR body so the slug is not read as the record
  number. A reviewer who sees the mismatch without the explanation will assume
  someone got confused — and the honest answer is that someone did, briefly.
