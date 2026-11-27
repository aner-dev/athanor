# ODD: audiobook-manual-ingest — ergonomic host-to-PVC audiobook ingest

Status: Active (Date: 2026-11-21)
Branch `feat/audiobook-manual-ingest` (worktree `homelab.feat-audiobook-manual-ingest`)
Lane: L2-L3 local (offline tests + dry-run only in this slice; live `kubectl`/ABS path is operator-run post-merge, no pre-merge cluster access)
Base: forgejo/main 6a23777a1efa59c565353baa1f7cf26dfd8503e6
TDD: on (deterministic offline tests with injected runner/API before the orchestrator)
Delegation: inline parent; explorer evidence from a separate read-only lane
Risk: item 1 (writes into the irreplaceable audiobook library) + item 3 (shared `qbittorrent-data` hardlink contract and ABS library/API contract); independent verifier required

Header: one ergonomic mise task that takes an optional host path, interactively resolves only the missing identity, stages bytes into the RWO claim through a throwaway pod, hardlinks them into the single audiobook SSOT with provenance, triggers ABS scan and verifies the item by exact title before reporting ready.

## Specs

- **S1:** "no podríamos configurar el audio bookshelf integration para que sea flexible y pueda inject y consume data from other directory pc owns o no ya que ahora mismo puedo tener un audiobook file en el host como puedo inyectarlo al pvc deberíamos encapsular todo eso en una mise task donde simplemente paso el file path como el argumento y se inyecta automáticamente y lo tengo en audiobookshelf UI listo para escuchar?"
- **S2:** "demasiados commands arguments no sería mejor que tirar simplemente el miserranco en el pat y que ahí me pregunte como en una TUI o parecido al read dash s command los argumentos me gustaría encontrar una forma más ergonómica y fácil de integrarlo"
- **S3:** "si me parece perfecto así que hace enforcement y énfasis en la documentación y diseño de la Mise Task y si ya puedes empezar a implementar todo el lane de punta a punta hacelo y avísame cuando podemos testear"

## Tasks

- [x] T1 Interactive host-side CLI: optional path, numbered picker, defaults, confirm, `--dry-run`/`--yes`/`--json` (S1,S2) Route: inline + tests Commit: this round (scripts/audiobook-manual-ingest.py)
- [x] T2 Manual record/provenance derivation from host bytes (S1) Route: inline + tests Commit: this round (scripts/audiobook-manual-ingest.py)
- [x] T3 Throwaway pod staging + importer execution on whole `/data` mount (S1) Route: inline + tests Commit: this round (scripts/audiobook-manual-ingest.py)
- [x] T4 ABS scan + exact-title/item read-back, credentials env-only (S1) Route: inline + tests Commit: this round (scripts/audiobook-manual-ingest.py)
- [x] T5 `mise/tasks/audiobook/ingest` wrapper with enforced help and error contract (S2,S3) Route: inline Commit: this round (mise/tasks/audiobook/ingest)
- [x] T6 Design/UX docs: path contract, prompts, failure modes, sample session (S3) Route: inline docs Commit: this round (docs/guides/audiobook-manual-ingest.md)
- [ ] T7 Local gates, signed commits, push and PR with full template (S1-S3) Route: inline + gt CLI Commit: pending
- [ ] T8 CI watch, independent verifier and merge (S1-S3) Route: inline + gt CLI Commit: pending

## Log

- L1: user verbatim 2026-11-21: "no podríamos configurar el audio bookshelf integration para que sea flexible y pueda inject y consume data from other directory pc owns o no ya que ahora mismo puedo tener un audiobook file en el host como puedo inyectarlo al pvc deberíamos encapsular todo eso en una mise task donde simplemente paso el file path como el argumento y se inyecta automáticamente y lo tengo en audiobookshelf UI listo para escuchar?"
- L2: user verbatim 2026-11-21: "demasiados commands arguments no sería mejor que tirar simplemente el miserranco en el pat y que ahí me pregunte como en una TUI o parecido al read dash s command los argumentos me gustaría encontrar una forma más ergonómica y fácil de integrarlo"
- L3: user verbatim 2026-11-21: "si me parece perfecto así que hace enforcement y énfasis en la documentación y diseño de la Mise Task y si ya puedes empezar a implementar todo el lane de punta a punta hacelo y avísame cuando podemos testear"
- L4: Design decision. The PC/host directory is an **ingress**, not a second library root and never a `hostPath` mount. The SSOT stays `qbittorrent-data:/data/media/audiobooks`, ABS reads its `/audiobooks` subPath, and Kubernetes wraps the ingest with a throwaway pod that mounts the **whole** claim at `/data`. This preserves `link(2)` device identity and the existing producer-owned writer split.
- L5: Explorer evidence. `mise/tasks/cluster/media-seed:66-129` already proves the RWO-crossing pattern: dry-run default, `--yes` gate, single PVC volume, uid/gid/fsGroup 568, PSS-restricted, cleanup trap, `kubectl cp`. For hardlinks the `subPath` at `media-seed:112` must be removed and the whole claim mounted at `/data` as in `apps/media/qbittorrent/base/helm-release.yaml:346-356`. ABS helpers: `scripts/abs-batch-upload.py:54-62` exact library name, `:149` scan; `scripts/abs-audio-apply.py:184-202` exact-title read-back. Credentials: `ABS_API_KEY` from `secret/host/agent/abs` (`apps/media/audiobookshelf/base/README.md:62`), env-only, never argv. Importer contract: `scripts/free-audiobook-import.py` requires `title`, `author`, `audio_file_count`, `audio_bytes`, `source_sha256`, `captured_at`, writes `.free-audiobook-import.json`.
- L6: Traps recorded. Two volume entries on one PVC hang the kubelet (`docs/til/2026-11-17-komga-double-volume-entry.md`); `subPath` gives `EXDEV` on `link(2)`; token must never reach argv/logs; failed verification keeps staged bytes and reports the pod instead of silently retrying; the ingester must not create/delete ABS libraries, run provider match or touch P3/P4.
- L7: T1-T6 evidence. RED observed first (13 errors, script missing); GREEN after implementation with 18 orchestrator tests + 17 importer tests OK (including `--suffix`, uppercase extension and JSON-mode coverage). Tests assert manual sha/provenance, stable directory hashing, prompt defaults/re-prompt/non-TTY failure, dry-run with zero runner/API calls and zero prompts, `i` repeating the plan, one-volume/no-subPath/pinned-digest pod manifest, cp/exec argv including `--suffix`, scan + exact-title detail read-back, pod cleanup on success with honest cleanup reporting, pod retention on importer failure, exit 2 on no source, and that the token never reaches stdout/stderr/argv. Wrapper enforces `#MISE description`, `#USAGE`, env-only credentials and exit codes 0/1/2. Guide documents the path contract, prompt order, pod shape, failure ownership and a sample session; ABS README points to it.
- L8: Independent verifier (jd-judge-a) returned one CRITICAL and four WARNINGs. Fixed all: (a) importer gained `--suffix` with default `.mp3`, so `.m4b` and other single-format directories import without renaming bytes; the existing MP3 contract is preserved by default and covered by a new importer test; (b) dry-run without a path now exits 2 without prompting, keeping `--json` clean; (c) wrapper declares `--url`; (d) confirm `i` reprints the plan; (e) cleanup return codes are checked and reported instead of hard-coding `deleted`. Live cluster/ABS path remains explicitly unproven in this slice.
- L9: Re-verifier (jd-judge-b) confirmed all L8 fixes and raised two WARNINGs, both fixed: `--json` + interactive `i` now prints the repeated plan to stderr so stdout stays parseable; importer suffix matching is case-insensitive so an advertised `Book.M4B` no longer leaves a failed pod. Final suites: 18 orchestrator + 17 importer tests OK. Repo-wide doc-link/odd-plan noise is pre-existing in untouched files; scoped checks are green.
