# T5 handoff — offline metadata ingester

- Files: `scripts/free-audiobook-metadata.py`, `mise/tasks/free-audiobook/metadata`, `tests/scripts/test-free-audiobook-metadata.py`.
- Behavior: offline IA-item JSON → normalised record on stdout; fail-closed on missing fields, malformed runtime, zero MP3s or absent Archive BitTorrent; no network, no secrets.
- TDD: RED observed before implementation (7 tests failed, script missing, exit 1); GREEN after implementation (7 tests OK, exit 0). The current suite has 12 tests after the fix-round provenance, initials and captured-at regressions.
- Parent verification: `python3 tests/scripts/test-free-audiobook-metadata.py` 7 tests OK at T5, 12 tests OK after the fix round; `py_compile` exit 0; `bash -n` exit 0; no network imports in the script.
- Rights: three new files only; no commit by worker; scratch bytecode prefix outside the worktree.
