# <feature-name> — <one-line objective>

<Two or three sentences: what is broken or missing today, and what this feature changes. Evidence, not the wish.>

Status: <Draft|Active|Closed>. Date: <YYYY-MM-DD> (last Status change).
Supersedes: <odd/tasks/<older>.md — omit this line when N/A>. Superseded-by: <odd/tasks/<newer>.md — omit this line when N/A>.

Branch `<type>/<slug>` from `forgejo/main` `<sha>`. Delivery: `<ask-on-risk|auto-chain|single-pr|exception-ok>`. Test runner: `<exact runner, or "none (<why>)">`.
Lane: `<L2-L3 local|instant|disposable-full|live|none>` (<why this lane for this diff>).

## Problem

<Optional — the harness mandates four parts (header, Specs, Tasks, Log) and this
is the one addition, kept because the harness authors' own plan uses it:
`gentle-shell/odd/tasks/2180-model-source-task-record.md`. Delete this section if
the header already carries the problem.>

## Specs

- **S1** <One requirement, constraint or acceptance criterion, WITH its check. Quote the user's exact strings, commands, error messages and examples verbatim; number and order them, but never summarise or reword those fragments. Mark assumptions as assumptions.>
- **S2** <...>

## Tasks

- T1 [ ] S1 — <one line: what this task does>. Route: <inline|delegated>. <Commit identity, or RED/GREEN evidence once it exists.>
- T2 [ ] S2 — <...>. Route: <...>.

## Log

- L1 (user, verbatim, <YYYY-MM-DD>): "<the user's original request, unedited>"
- L2 (<evidence|decision|process|open|state>, <YYYY-MM-DD>): <later corrections verbatim with their date, problem analysis, rationale for accepted changes, verification evidence, progress, next step. Every task marked `[x]` needs an entry here citing its handoff envelope (`odd/<feature>/handoff/<phase>`).>
