# Handoff envelope — T6 — checks (inline)

Evidence commit: `see L6`. Lane: `odd/tasks/simplex-relay-hardening.md`.

`check-adr.sh` PASS 6/6 over 154 files. `check-doc-links.sh`: zero findings attributable to this slice; the
10 NEW are pre-existing drift in files this branch never touched, and a two-part citation had to be
rewritten to full repo-relative paths because the checker matches paths, not intent.
`check-odd-plan.sh` PASS for this plan. `check-base-integrity.sh --base forgejo/main --all` PASS.
