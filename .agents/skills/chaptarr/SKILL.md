---
name: chaptarr
description: "Trigger: Chaptarr API, import, refresh, manual import, live attestation, W3/W7/W8/W9. Key-safe pilot evidence; humans own mutations and verdicts."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Load for Chaptarr W3/W7/W8/W9, import/refresh or manual-import evidence. Read `references/chaptarr-api.md` first. Live use is post-merge, single-writer; pre-merge stays in `k3d-local-dev`.

## Hard Rules

- Check post-merge status, one writer and HelmRelease revision before live reads; never probe live from a pre-merge worktree.
- Never print the app-minted key. Derive `ApiKey` from `/config/config.xml` in one in-pod shell; never call `/api/v1/config/host` or `/initialize.json`, nor use `?apikey=`.
- No unrecorded live mutation: POSTs, imports, refreshes and pod deletes need a human gate + dated Log entry (operator, command, result) before execution. The human chooses corpus/author and authorizes; the agent then executes and records the observed result. Never pick corpus or author on the human's behalf.
- W3 stays `kubectl delete pod` with recorded ceremony; `POST /api/v1/system/restart` is a process restart, not a substitute.
- W8 stays a human verdict; book/file data is evidence only, never a "belongs to another title" decision.
- `GET /api/v1/system/proxy/debug` proves config, not packet traversal; W9 needs 407 count + human metadata attestation.
- Record PASS/FAIL/NOT RUN per W from stated evidence; zero log matches mean "literal absent in that window", not "no leak".

## Decision Gates

| Need | Route | Owner |
|---|---|---|
| W3 | digest before/after; agent `kubectl delete` after recorded gate | human authorizes, agent executes |
| W7 | gated import POST; poll command/pending-import | human corpus, agent executes/reads |
| W8 | disk + book/bookfile data | human verdict, agent gathers |
| W9 | gated RefreshAuthor + logs; proxy debug = config only | human authorizes/attests, agent executes/reads |

## Execution Steps

1. Confirm writer/artifact; load runbook and API reference.
2. Run reads with the key-safe in-pod pattern: curl where available, otherwise the documented bash `/dev/tcp` fallback. If key derivation fails, stop; never use a key-returning endpoint or `wget --header` with the key in argv.
3. At mutation gates, present exact command and target, obtain and log the human authorization, then execute it and read status/result/exception and logs.
4. Fill runbook template: per-W PASS/FAIL, timestamps, caveats, blockers. No Phase B claim.

## Output Contract

Return post-merge check, per-W PASS/FAIL/NOT RUN with evidence, human actions, Log reference, blockers. Never emit key or claim acceptance.

## References

- `references/chaptarr-api.md` — endpoints, key-safe curl, caveats.
- `docs/guides/chaptarr-live-attestation-runbook.md` — commands, PASS rules, template.
- `odd/literature-realm/testing-plan.md` — W3/W7/W8/W9 assertions.
- `AGENTS.md` — live writer and secret boundaries.
