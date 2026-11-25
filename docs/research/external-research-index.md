# External research index — stable XREF ids

Status: Active. Owner: operator. Created 2026-11-24 by `refine/offrepo-research-index` (S2, S6).
This is the only registry of curated material that lives in the private
`~/sysadmin` lane. Homelab documents reference the id; the named detail stays
in the upstream file. The rule and the `upstream:sysadmin/<neutral path>` form
are defined in [`docs/conventions/cross-repo-references.md`](../conventions/cross-repo-references.md).

`upstream` paths are relative to the sysadmin worktree
`~/workspaces/sysadmin.docs-homelab-research-migration` and are checked by
`bash scripts/check-external-index.sh` when that worktree is present.

| XREF id | Neutral description | Upstream path | Date | Owner |
| --- | --- | --- | --- | --- |
| XREF-001 | Curated docs-only decision on a denied acquisition provider paired with a torrent-plane egress subscription: access tiers, provider gates, legal postures and stale claims | upstream:sysadmin/docs/research/homelab-acquisition-sources/research/acquisition-vpn-decision.md | 2026-11-22 | operator |
| XREF-002 | Evaluation of ebook manager/downloader bridges and the unvalidated PDF path; verdict was not to integrate | upstream:sysadmin/docs/research/homelab-acquisition-sources/research/ebook-backend-evaluation.md | 2026-11-22 | operator |
| XREF-003 | Free/public-domain audiobook metadata SSOT with its allow/deny table, normalised record and crosswalk | upstream:sysadmin/docs/research/homelab-acquisition-sources/research/text-formats-source-notes.md | 2026-11-20 | operator |
| XREF-004 | Short audit of four external harness repositories and their adoption verdicts | upstream:sysadmin/docs/research/homelab-acquisition-sources/research/platform-fixes-source-notes.md | 2026-11-18 | operator |
| XREF-005 | Notes tying file-format selection to a denied-acquisition study, including the unverified file-type-filter claim | upstream:sysadmin/docs/research/homelab-acquisition-sources/research/research-index-source-rows.md | 2026-11-17 | operator |
| XREF-006 | Retired index rows describing the curated acquisition studies now held in the private lane | upstream:sysadmin/docs/research/homelab-acquisition-sources/research/harness-source-notes.md | 2026-11-22 | operator |
| XREF-007 | Spoken-library metadata source-gate row: prohibited providers, conditional providers and the explicit-match rule | upstream:sysadmin/docs/research/homelab-acquisition-sources/conventions/state-pipeline-source-gate.md | 2026-11-19 | operator |
| XREF-008 | Host-plane state-pipeline source-registry row for denied acquisition corpora | upstream:sysadmin/docs/research/homelab-acquisition-sources/conventions/spoken-library-source-deny.md | 2026-11-20 | operator |
| XREF-009 | URL-ingest source contract: the denied-source clause of the channel-level gate | upstream:sysadmin/docs/research/homelab-acquisition-sources/conventions/spoken-library-skill-deny.md | 2026-11-22 | operator |
| XREF-010 | Human spoken-library guide's prohibited-source rule and operator-owned allowlist | upstream:sysadmin/docs/research/homelab-acquisition-sources/conventions/metadata-discovery-deny.md | 2026-11-18 | operator |
| XREF-011 | Out-of-tree feature plan for the denied acquisition and VPN planes, kept as a pending decision record | upstream:sysadmin/docs/research/homelab-acquisition-sources/research/metadata-ssot-source-deny.md | 2026-11-22 | operator |
| XREF-012 | Literature-realm tracker history that carried the original denied-source decision context | upstream:sysadmin/docs/research/homelab-acquisition-sources/guides/spoken-library-guide-deny.md | 2026-11-17 | operator |
| XREF-013 | Metadata-enrichment tracker's local-policy evidence row for prohibited sources | upstream:sysadmin/docs/research/homelab-acquisition-sources/guides/audiobook-ingest-deny.md | 2026-11-19 | operator |
| XREF-014 | Host-plane testing plan rows for the opaque denied-source id and its fail-closed assertions | upstream:sysadmin/docs/research/homelab-acquisition-sources/odd/literature-realm-source-notes.md | 2026-11-20 | operator |
| XREF-015 | Chaptarr pilot handoff note on the deferred reader and acquisition decision | upstream:sysadmin/docs/research/homelab-acquisition-sources/odd/chaptarr-pilot-handoff-notes.md | 2026-11-22 | operator |
| XREF-016 | Free-audiobook metadata handoff denylist note | upstream:sysadmin/docs/research/homelab-acquisition-sources/odd/abs-metadata-policy-notes.md | 2026-11-20 | operator |
| XREF-017 | Spoken-library agent skill's prohibited-source rule (vault DENY) | upstream:sysadmin/docs/research/homelab-acquisition-sources/odd/state-pipeline-testing-source-notes.md | 2026-11-19 | operator |
| XREF-018 | Metadata-discovery protocol's denied-source token policy for source-derived descriptions | upstream:sysadmin/docs/research/homelab-acquisition-sources/odd/free-audiobook-deny-notes.md | 2026-11-20 | operator |

## Validator contract

`bash scripts/check-external-index.sh` scans every Markdown file in this repo
for `XREF-[0-9]+`, requires each id to appear exactly once in the table above,
and checks that each upstream target exists when the sysadmin mirror tree is
present. It skips the target check (with a printed `SKIP`) when the private lane
is absent, so CI without that worktree stays green. Repeated use of a valid id
in different documents is expected and is not a duplicate definition.
