# ODD: abs-subtitle-probe — is the transcript layer viable today?

Status: Active (Date: 2026-11-22)
Branch `pilot/abs-subtitle-probe` (worktree `homelab.pilot-abs-subtitle-probe`)
Lane: L2-L3 local for ASR; one scoped live ABS sidecar probe is authorized by the user's "testemos"
Base: forgejo/main 20cee1131076afa120da9eae1e172295d339fb1f
TDD: on for any script produced; this pilot itself is the evidence
Risk: item 5 (external upstream feature maturity), item 3 (ABS item metadata shape); no ABS core patch allowed

Header: time-boxed probe to answer two questions: (1) does faster-whisper produce usable ES/EN transcripts and WebVTT sidecars locally, and (2) does ABS 2.38 see or serve a VTT sidecar without patching upstream? No patch to ABS, no fork, no dependency on unmerged PRs.

## Specs

- **S1:** "la decisión para los subtítulos según maintainers deberíamos esperar a que creen esas feature requests y lo añadan y no deberíamos parchear? eso es lo que entendí. pero estás seguro? o entendí mal?"
- **S2:** "O debemos hacer un testing para esto del subtitle y Faster Whisper o tenemos que analizar algo más primero antes que eso ya que la mejor forma de comprobar si una feature es viable es testeando, así que testemos."

## Tasks

- [x] T1 Set up isolated faster-whisper environment and probe ES/EN clips with `base` model (S2) Route: inline Commit: this pilot (scripts/probe-whisper.py)
- [x] T2 Compare `base` vs `small` on a short sample and record RTF plus observable transcript quality (S2) Route: inline Commit: this pilot (odd/tasks/abs-subtitle-probe.md)
- [x] T3 Copy one generated `.vtt` into one ABS item via throwaway pod, rescan, inspect `libraryFiles` and transcript endpoint (S1,S2) Route: inline + scoped live Commit: this pilot (scripts/probe-vtt-sidecar.sh)
- [x] T4 Veredicto: local transcript default, optional VTT, and explicit wait-for-upstream decision (S1,S2) Route: inline Commit: this pilot (odd/tasks/abs-subtitle-probe.md)

## Log

- L1: user verbatim 2026-11-22: "la decisión para los subtítulos según maintainers deberíamos esperar a que creen esas feature requests y lo añadan y no deberíamos parchear? eso es lo que entendí. pero estás seguro? o entendí mal?\nO debemos hacer un testing para esto del subtitle y Faster Whisper o tenemos que analizar algo más primero antes que eso ya que la mejor forma de comprobar si una feature es viable es testeando, así que testemos."
- L2: Upstream evidence from web search: ABS PR #2918 (VTT transcript player) is draft/open; issue #2919 (transcription/subtitle support) is open; issue #5683 (expose/download podcast transcripts via API) is open; v2.38 release notes contain no merged transcript player. Therefore "no patch ABS core" is correct, but "wait passively" is not: probe first.
- L3: Repo evidence: `apps/media/transcribe/base/cronjob.yaml:77-97` already runs faster-whisper 1.2.1 CPU int8, model default `base`, but hardcodes `language="es"`; pilot RTF was 0.10 base / 0.28 small (`docs/research/spoken-pilot-kabbalah.md`). Host has no dGPU (`docs/conventions/hardware-limits.md:11-13`), so local ASR is CPU-bound. ABS API docs cite `libraryFiles` as the current discovery surface; no documented transcript endpoint.
- L4: Constraint: the live probe touches exactly one existing ABS item, adds one `.vtt` sidecar, rescans, and records API/UI-observable effects. No ABS patch, no fork, no new library, no permanent policy change. If the probe shows no player effect, transcript remains a vault/P3 layer and upstream wait is confirmed.
- L5: ASR evidence. Local `faster-whisper 1.2.1` CPU int8 in `/tmp/fw-venv` produced: ES `base` 180 s → RTF 0.219, language `es` p=1.0, 22 segments; EN `base` 180 s → RTF 0.103, language `en` p=1.0, 28 segments; ES same 60 s → `base` RTF 0.191 vs `small` RTF 0.537, both 8 segments. Quality on the Spanish sample was comparable; `small` introduced `aviesa` where `base` kept `atraviesa`, and changed `Artur` to `Arthur`. Verdict: `base` is the default; `small` is not worth 2.8× CPU for this sample.
- L6: ABS sidecar evidence. Injected `es-base.vtt` as `/data/media/audiobooks/Critón o del deber/JECswDISL4s.vtt` through a throwaway pod; scan completed. `GET /api/items/c43b1d0e-d0be-4b06-9d17-085adb98d948` then showed `libraryFiles`: `JECswDISL4s.webm` (`ino=100663430`, `fileType=audio`) and `JECswDISL4s.vtt` (`ino=100663433`, `fileType=unknown`). `GET /api/items/:id/file/100663433` returned HTTP 200 with raw WEBVTT. The draft PR endpoint `GET /api/items/:id/file/100663433/transcript` returned HTTP 404. Therefore ABS sees and serves the sidecar as a plain file but has no transcript UI/API in 2.38. The injected VTT was removed and a final rescan restored `libraryFiles` to exactly `JECswDISL4s.webm`.
- L7: Final decision. Do **not** patch ABS core or fork the player: upstream PR #2918 is draft/open, issue #2919 is open, and maintainers note active v3 frontend rewrite. Keep transcripts in the vault as P3/P4, generated locally with faster-whisper `base` and parameterized language from the episode spec. A `.vtt` derivative is cheap to produce and can be attached as a sidecar for external consumers, but it is not a player feature until upstream lands. A paid ASR API remains out of scope without a separate sysadmin policy/privacy/cost lane; no such provider is audited for audio in this repo.
