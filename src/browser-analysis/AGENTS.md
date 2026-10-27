# browser-analysis — local agent tooling lane (non-shipping)

Stack/design-token analysis CLI and qutebrowser userscripts. Operator README:
[README.md](README.md).

## Nature of this directory

This is NOT a deployable homelab app. The ADR-074 exit contract (image digest,
registry push, requests/limits) is explicitly out of scope here: nothing under
this directory is referenced by Flux or packaged in OCI. It runs locally out of
the repo on the user's workstation. If it ever becomes a deployed service, it
must graduate to the full ADR-074 app contract first.

## Language / tooling

- `detect-stack` + `userscripts/webstack`: bash shebang scripts (own interpreter
  declared; safe to run under any interactive shell), one python file.
- Detection backend: `wappalyzer-python3==0.0.11`, consumed via
  `uv run --with 'wappalyzer-python3==0.0.11' --no-project` (library, no CLI
  entrypoint). PIN NEVER FLOATS. Never pass `update=True`.
- Search tooling in any future scripts here: rg/fd/sd (never grep/find/sed).
- JSON validation in wrappers: `jq` if present, else python fallback.

## Tests

No test framework is wired (shell glue, recorded TDD source: none). Functional
spec lives in `odd/tasks/web-analysis-tooling.md` T2 checks: local HTTP fixture,
JSON parse, fifo message line, failure paths.
