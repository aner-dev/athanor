# Cross-repo references — curated material lives in ~/sysadmin

Status: normative. Lane: `refine/offrepo-research-index` (S2, S6, T1/T4/T5).
Applies to every Markdown file in this repository, including ODD plans, handoffs and agent skills.

## The rule

`XREF-NNN` is the **only** way to point at curated material in `~/sysadmin` from
homelab prose. The stable id is registered in
[`docs/research/external-research-index.md`](../research/external-research-index.md);
the index holds the neutral description, the upstream path, the date and the
owner. A reader follows the id to the index, not a guessed path in another
worktree.

When an inline locator is genuinely needed, the accepted form is
`upstream:sysadmin/<neutral path>` — relative to the private sysadmin worktree.
It must accompany the XREF id, never replace it. A bare path into `~/sysadmin`
is not a valid reference: it reads as if it lived in this repo and it leaks a
private tree layout into public documentation.

Consequences for authors and agents:

- No source names of denied acquisition material belong in homelab prose,
  filenames, commit messages or examples. Use the neutral description and the
  XREF id; the named provenance stays in the private lane.
- Reusing an existing id is preferred over inventing a new one. A new curated
  document gets the next free id in the index, in the same work unit that adds
  the pointer.
- Historical text can be neutralised; history rewriting is explicitly out of
  scope for this slice.
- `upstream:` (with or without the `sysadmin/` prefix) is an escape hatch, not
  evidence. `scripts/check-doc-links.sh` deliberately does not validate it —
  its regex only resolves relative links and in-repo backticked paths, so a
  backticked `upstream:sysadmin/...` line counts as **non-validated**. The
  mandatory companion check is `bash scripts/check-external-index.sh`, which
  rejects unregistered ids, duplicate ids and missing upstream targets when the
  sysadmin worktree is present.

## Quick contract

| Need | Write | Do not write |
| --- | --- | --- |
| Refer to curated external research | `See XREF-007 in docs/research/external-research-index.md` | a source name or a bare `~/sysadmin/...` path |
| Name the upstream file inline | `upstream:sysadmin/docs/research/homelab-acquisition-sources/...` plus its XREF id | a relative link that pretend-resolves in this repo |
| Verify the pointers | `bash scripts/check-doc-links.sh` **and** `bash scripts/check-external-index.sh` | only `check-doc-links`, which skips `upstream:` |
