# T4 handoff — import writer design

- Design doc: `docs/guides/free-audiobook-import-writer.md`
- Verdict: qBit + import script own the byte path; ABS keeps RW metadata/progress per ADR-121; no new PVC or namespace.
- Mount: whole shared claim, no `subPath` for writers; `EXDEV` avoidance recorded.
- Ingest contract: 25 × 128Kbps MP3 as one book; expected 764,651,571 B / 47783 s; M4B alternative deferred pending live proof.
- Fail-closed on existing destination; hardlink only; no tag rewrite; source never deleted on failed verification.
- Egress: single IA FQDN through gost + `toEndpoints`; no world lane.
- Risk items 1 and 3 handed to T6 verifier.
