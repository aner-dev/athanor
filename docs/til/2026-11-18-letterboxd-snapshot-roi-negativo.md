# Letterboxd whole-DB snapshot has negative ROI

## Context

Cine Harness P2 needed a "popular opinion" baseline air-gapped in disk. Proposal: one-time vendored CSV snapshot of the whole Letterboxd database at a fixed point in time, browsed via Tor Browser + VPN.

## Surprise

Letterboxd exports only YOUR data (`letterboxd.com/user/exportdata/`), and the API denies data-analysis, LLM/GPT and personal projects by written policy (`letterboxd.com/api-beta/`). There is no legal bulk path — a whole-DB snapshot means scraping against ToS and rate-limits for millions of noisy ratings. Browsing public lists via Tor+VPN works fine for punctual research (no login), but it contributes nothing to the harness and must not be wired.

## Next time

For the air-gapped popular baseline, vendor timestamped public dumps instead: IMDb public datasets (`title.basics` + `title.ratings`) + TMDb daily exports + punctual curated Letterboxd lists. Date + sha256, P2-rented, never a criterion. Full decision: `docs/research/cine-harness-decision.md` (addendum 2026-11-18).
