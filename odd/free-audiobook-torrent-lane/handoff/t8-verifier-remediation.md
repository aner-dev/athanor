# T8 handoff — verifier remediation

- Fixed ingester: adds `source_sha256` (exact input bytes) and `captured_at` (deterministic via `--captured-at`, UTC `Z` default); Oxford-comma narrator tokens handled.
- Added audio-byte writer: `scripts/free-audiobook-import.py` with fail-closed collision/count/byte checks, hardlink-only import, namespaced `.free-audiobook-import.json` sidecar, rollback of only this run's links, source never deleted.
- Added mise wrapper `mise/tasks/free-audiobook/import`.
- Amended `docs/guides/free-audiobook-import-writer.md`: importer is sole writer of AUDIO BYTES; ABS keeps pre-existing RW sidecar/progress/cover-cache writes. No new PVC/namespace.
- TDD: metadata RED 10 tests failed, import RED 12 tests failed; GREEN 10 + 12 OK.
- Parent verification: both suites OK, `py_compile` both scripts exit 0, `bash -n` exit 0.
- Remaining human gate: G4 operator tick / accepted substitute (S5); no row ticked by agent.
