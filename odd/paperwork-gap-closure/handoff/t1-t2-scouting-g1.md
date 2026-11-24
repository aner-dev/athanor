# T1 + T2 handoff — scouting synthesis and G1 footprint

Tasks: T1/S1-S2, T2/S3. Routes: delegated scouts + inline smoke.

## T1 evidence

Three `gentle-ai-explore` tasks returned primary-source evidence: `mwuzgakl-2-ay2l` (Papra gates: single rootless container, SQLite default, filesystem/S3/Azure storage, internal Tesseract OCR, `org_<id>` ingestion folder, REST+CLI+API keys, no documented bulk export or backup runbook, no-mutation architecture), `mwuzgako-3-uakc` (local glossary had no paperwork term; ADR-128 is Proposed on canonical base `bcc02ff3` and Accepted only on unmerged `7c57900a4`; ADR-144 is Accepted and supersedes ADR-143 only; PKM/sysadmin are complements, not SSOT), `mwuzgakp-4-7lrw` (paperless needs broker/Postgres/migrations but has `document_exporter`; nexpaper one container/SQLite but prior CPU FAIL; papiro 0-star days-old with export+MCP; godocs thin; autofile needs Postgres/Redis; Stirling-PDF is a toolbox). Worker `mwuzriqb-5-rs43` appended the synthesis as Spanish §10 of `docs/research/document-management-alternatives.md` (16 insertions, 0 deletions; one pending placeholder), and worker `mwuzriqg-6-muya` updated the existing INDEX row (one line).

## T2 evidence

Disposable podman smoke, image `ghcr.io/papra-hq/papra:latest` id `00025e528d46a...`, image size `961199783` bytes. First two attempts failed with SQLite `ConnectionFailed(... code 14)` because the rootless image runs as uid 999 while the bind mount was owned by host uid 1000; fixed with `--userns keep-id`. Ready after 7 s. Idle measurement: `podman top` RSS sum `348332` KiB = `340.2` MiB; main `node dist/index.js` RSS `304628` KiB; `ps` CPU time stayed `00:00:02` over a 10 s window (≈0 CPU). That is PASS against the local G1 shape `≤1.5 Gi / ≤ 500 m`; multi-page OCR timing remains a separate sub-check.
