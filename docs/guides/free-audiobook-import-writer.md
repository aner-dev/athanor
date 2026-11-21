# Free audiobook import writer — design verdict

Status: Active design for `feat/free-audiobook-torrent-lane`.
Scope: WHAT verdict for the byte path from an Internet Archive torrent to Audiobookshelf. No manifests in this slice; HOW authoring stays with `app-template-workload`, `storage`, `design-cilium-policy` and `namespace-contract`.

## 1. Verdict table

| Decision | Verdict | Evidence | Owner |
|---|---|---|---|
| Source / transport | Internet Archive `Archive BitTorrent`, qBit download client in `media`; no Soulseek in this lane | handoff T3; Prowlarr `internetarchive.yml` | provider gate (done) |
| Writer identity | qBit owns the download tree; the import script is the **sole writer of audio bytes** in the `audiobooks` subtree; ABS writes only sidecar/progress/cover-cache bytes, an existing exception in its mount contract | `apps/media/audiobookshelf/base/helm-release.yaml` producer-owned comment; ADR-121 decision 3 | this doc |
| Mount shape | qBit and importer mount the **whole** shared claim, no `subPath`; `link(2)` across separate `subPath` views returns `EXDEV` and silently degrades to a 2× copy | `docs/conventions/metadata-enrichment.md` R3, storage Q2e | `storage` HOW |
| Storage class | existing `longhorn-media-retain` claim; no new PVC, no new namespace | ADR-121 decision 3, ADR-114 | `storage` HOW |
| Backup lane | retained library: Longhorn snapshots + RustFS/snapshot path; no re-acquisition assumption | ADR-121 context, ADR-047 | `storage` HOW |
| ABS ingest contract | **25 × 128Kbps MP3 as one book**; bundled M4Bs are an alternative only if ABS proves they merge into one item | IA metadata field sizes in T2 handoff | this doc |
| Verification | after ABS scan, `GET /api/items/:id` and sum `media.audioFiles[*].metadata.size` / `.duration`; expected 764,651,571 B and 47783 s for the MP3 set | P7 contract, T2 handoff | this doc |
| Secrets | none new; ABS token stays pod-scoped in the deploy lane, never in this script | ADR-088 / handoff P1-P7 precedent | `bao-operator` |
| Metrics / logs | no `/metrics` on this path: declare NO scrape; stdout logs only | workload-decision-review observability triage | this doc |
| Egress | one FQDN from the IA definition; use the in-family gost proxy with `toEndpoints`, never open `world`, never rely on the mute `toFQDNs` cache | `arr-movies-series` proxy plane | `design-cilium-policy` HOW |
| Priority / chart | no new workload: mise task on the host, qBit and ABS already deployed | no new Deployment in this slice | `helmrelease-baseline` |

The ABS mount is RW through a `subPath`, but its own manifest declares the media producer-owned: the youtube-vendor Job writes there and ABS reads, with RW only for progress-adjacent writes and cover caches. This lane inherits that exact split; it does not introduce a second writer of audio bytes, nor a new PVC or namespace. The generic "writer único por subtree" rule is satisfied at the audio-byte level.

## 2. Ingest contract

1. Torrent lands in qBit's complete tree under the IA item identifier.
2. Importer selects **only** files whose IA `format` is `128Kbps MP3`; it ignores PDF/OCR/JP2 derivatives and the duplicate `VBR MP3`, `Ogg Vorbis` and `64Kbps` renditions.
3. Destination is a single `audiobooks` subtree named from the normalised record (`title` + `author`), created with the media identity; no overwrite, no silent suffixing. Fail closed if the destination already exists, mirroring the collision policy of the hardened bridge.
4. Files are **hardlinked**, not copied or rewritten. No tag rewrite and no metadata injection into the audio bytes: that would create a new inode and orphan the seeded source.
5. A namespaced sidecar `.free-audiobook-import.json` carries P0 identity (`source`, `source_id`, `runtime_seconds`, `audio_bytes`, `license_url`, `torrent_btih`) and provenance (`captured_at`, `source_sha256` from the ingester). It never uses ABS's `metadata.json`, which the ABS scanner treats as a metadata source. The importer rejects any record missing or malformed provenance before creating the destination. P3/P4 stay in the vault.
6. Trigger an ABS scan for the library, then verify by effect with the expected size and duration. If verification fails, keep the source and report; never delete on a failed check.

## 3. Why MP3 and not M4B

The two bundled M4B files split the volume into parts 1–12 and 13–25. Ingesting both as-is would create two ABS items, not one book. The 25 original MP3s form one contiguous album-style folder that ABS indexes as one item with chapter-like tracks, and their summed size/duration is directly derivable from the IA metadata. M4B becomes a follow-up only if a live probe proves ABS merges them into one item.

## 4. Deploy-lane proofs (not claimed by this slice)

- Confirm by effect that the importer's hardlink and the qBit seed see the same device and inode; the offline tests assert inode/device equality on a local hardlink.
- Confirm the ABS item’s summed size/duration matches the expected values within sub-second tolerance.
- Confirm the gost/`toEndpoints` egress path for the single IA FQDN in k3d.
- Operator acceptance of G4 and of the Ginzberg substitute for the S5 Scholem target.
