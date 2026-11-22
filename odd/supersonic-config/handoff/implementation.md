# Handoff: supersonic-config implementation

Feature doc: `odd/tasks/supersonic-config.md` (S1-S5).
Branch: `feat/supersonic-config`, base refreshed by signed merges; current base `forgejo/main@153c06d78`.
Worktree: `~/workspaces/homelab.feat-supersonic-config`.

## T1 — spec, provenance, applier, wrapper (S1-S2)

- `config/host/supersonic/settings.spec.json`: DATA, `schema_version: 1`, one active profile `lan-http`, one Subsonic server entry (`http://navidrome.athanor.local`, HTTPS as `AltHostname`), `SaveQueueToServer=true`, `ForceRawFile=true`, `RequestTranscode=false`. No credential value; the generated non-secret `Username` was added under S6 and lives in `handoff/credential.md`.
- `config/host/supersonic/vendor/config.go` + `PROVENANCE.md`: upstream v0.22.1 vendored byte-identical, sha256 `cbf60a42c70dae137f179afdb09766c02d2c7a28886cbb8c6f840b2b74aad3a4`.
- `config/host/supersonic/apply.py`: stdlib applier; offline dry-run, merge without delete, `/proc` running-app guard, timestamped backup, atomic write, readback, idempotence, exit codes 0/1/2/3.
- `mise/tasks/supersonic/config`: thin executable wrapper.

## T2 — router skill (S3)

`.agents/skills/supersonic-config/SKILL.md`: thin router to spec/provenance/apply/guide; no duplicated schema, no credential values.

## T3 — human guide (S4-S5)

`docs/guides/supersonic-config.md`: install command `yay -S aur/supersonic-desktop` (0.22.1-1), human credential step, dry-run/apply/idempotence procedure, cleartext LAN caveat, remaining operational steps, and the evidence-based "do not install Tempus just in case" verdict. Parent corrected the worker's stale paragraph that still called Tempus a typo and treated subtracks resume as unverified.

## T4 — parent review

Worker scratch tests (18 checks, RED path proven before implementation) were reported but are outside the worktree. Parent re-ran the dry-run/apply/second-run proof in an isolated temp config dir and ran the repo gates; results are appended below after verification.

## Parent verification results (2026-11-22)

- `python3 -m json.tool config/host/supersonic/settings.spec.json` → 0.
- Python compile check on `config/host/supersonic/apply.py` → 0.
- `bash -n mise/tasks/supersonic/config` → 0.
- Vendored SHA-256: `cbf60a42c70dae137f179afdb09766c02d2c7a28886cbb8c6f840b2b74aad3a4`, matches PROVENANCE.
- Isolated proof with `SUPERSONIC_CONFIG_DIR=<mktemp>/cfg`: dry-run exit 1 with `14 changed / 0 unchanged` and no files; apply exit 0 with readback verified; second run exit 0 with `0 changed / 14 unchanged`; exactly one `config.toml` in the temp dir. Temp dir removed.
- `scripts/check-odd-plan.sh odd/tasks/supersonic-config.md` → PASS 1 / FAIL 0 after the Log line enumerated T1, T2, T3 and T4 individually.
- `scripts/check-base-integrity.sh --base forgejo/main --all` → PASS ancestry/tree drift. The base moved repeatedly: private rebase onto `33ac15426` (before push), then shared signed merges onto `0cc1a4e54` and `153c06d78` (no rebase after push, update-strategy rule 4). Latest position: 7 ahead / 0 behind; odd-plan PASS 1/0; applier dry-run 1 / apply 0 / second run 0.

## Not proven here

AUR install needs a password (`sudo -n` / `doas -n` both fail), so it stays a human step. First-run credentials, library seed, and live Supersonic playback are post-install human checks. No push, PR, merge or worktree retirement has been performed.
