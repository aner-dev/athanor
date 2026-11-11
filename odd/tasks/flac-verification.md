# ODD: flac-verification skill — quality gate pre-import

Status: Active. Branch: `feat/qbittorrent-post-vpn` (private, sin upstream — `git rev-parse @{u}` = fatal no upstream).
Authorized by: user 2026-11-11 ("instala y ejecutá todo vos, testeá deeply. Supongo que una FLAC verification agentic skill es necesaria como minimo").
Scope: skill read-only + installs workstation. No manifests, no secrets values, no VPN purchase.
TDD: disabled (shell/docs/skill; verify by effect). Delivery: `ask-on-risk`.
Route: delegated-direct (mapping fired: 4+ files). Evidence budget fired → explorer mwclf1u9-8-fluz.

## Specs

- S1 (user verbatim): "analizá thoroughly como implementar y documentá la research curada, lee data del 'arr stack' para ver si esta en sync y es reliable, ya que hay bastantes tools que no conzoco."
- S2 (user verbatim): "pero, con que los agentes tengan las agentic skills necesarias es lo optimo, yo orquestro."
- S3 (user verbatim): "instala y ejecutá todo vos, testeá deeply."
- S4 (user verbatim): "Supongo que una 'FLAC verification' agentic skill es necesaria como minimo."
- S5 (shell error, user verbatim): `cargo install --path` sin arg + `fatal: destination path '/tmp/flaccheck' already exists` + `zsh: permission denied: /tmp/flaccheck/crates/flaccheck-cli` — causa: comando partido en dos líneas por paste zsh.
- S6 (sync gaps VERIFIED por scout): arr-music sin paso verificación (hueco); ADR-116 Proposed (INDEX pendiente); grieta Opus: ADR dice Navidrome transcode, PKM dice opusenc manual — real es ffmpeg libopus on-the-fly; DR TT vs dr14_t.meter no comparables; rsgain escribe tags → solo lane writer único; mise.toml cero audio tools; catalog.yaml no es registro skills.

## Tasks

- [x] T1 — Mapping arr-stack sync (scout mwclf1u9-8-fluz DONE, evidencia arriba).
- [x] T2 — Instalar flaccheck + tooling y testear by effect DONE 2026-11-11: binario `~/.local/share/cargo/bin/flaccheck` v0.1.2 (cargo 1.99.1, 1m06s, `--path crates/flaccheck-cli --locked`, no crates.io). Test /tmp/flactest: `flac -t` PASS ambos (integridad ≠ autenticidad); `flaccheck scan json`: fake128.flac TRANSCODED conf 0.73 cutoff 16500Hz guess MP3 128, genuine.flac seno INCONCLUSIVE conf 0.10 (abstención honesta). Solo `flac+ffmpeg` previos en workstation; opusenc/sox/spek/beets/picard/rsgain siguen MISSING.
- [x] T3 — Crear `.agents/skills/flac-verification/SKILL.md` mínima DONE 2026-11-11: frontmatter name/Trigger/license (molde arr-music), 6 pasos barato→caro, enganche post-complete/pre-import, NO-hacer explícito, evidencia test incluida.
- [x] T4 — Documentar research curada (este doc + `docs/research/melomania-base.md`, ADR-116, `~/pkm/102-melomania.md`, skill evidencia). Research curada: flaccheck > redoflacs(locke hygiene) > rsgain(RG2) > dr14_t.meter(report-only) > ffmpeg headless > beets badfiles; NO instalar: FFTF/LAC/auCDtect/CUETools/foo (cerrados/Win/abandonados).

## Checks

- `flaccheck --help` exit 0 + `flaccheck scan` JSON con results[].transcode_verdict.
- `flac -t` sobre muestra real exit 0.
- Skill frontmatter: name/description-con-Trigger/license (molde arr-music).
- No `Co-Authored-By`, commits `git commit -S -s` cuando se commitee (push/PR decisión usuario).

## Log

- L1 — User verbatim 2026-11-11 17:48: shell paste roto por salto línea + /tmp ocupado. Fix: one-liner con `;` + `rm -rf /tmp/flaccheck` previo o reuse, `--path` con arg completo.
- L3 — Token ack 2026-11-11 (PR track): human acked host-mint request nonce 8fb99cd23ee2 (forgejo_admin, write:repository, ephemeral mint-use-DELETE, no OpenBao record). Mint id=50 OK, pr create refused (needs read:user), revoked clean. Re-ack nonce 149cbefb4a06 (read:user,write:repository, same purpose). Gate gt:check-scopes exit 0 route (a) imposible sin valor sembrado → path (b) dentro del techo.
- L2 — Scout mapping DONE: tabla sync (arr-music parcial, torrent-plane sí, ADR-116 sí con grieta Opus, mise hueco), diseño skill 6 pasos, comando cargo correcto (no publicado en crates.io, solo git+path).
