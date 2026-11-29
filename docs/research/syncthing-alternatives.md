# Syncthing is the Android transport, not the photo engine — alternatives assessment

**Answer first:** Syncthing is the strongest niche fit for moving files from an Android phone into this homelab: Go end-to-end, MPL-2.0, cryptographic device identity, block transfer over TLS, and no vendor cloud requirement. It is a **transport**, not a photo engine: no timeline, EXIF index, face or semantic search, and at-rest encryption exists only in a beta "untrusted" folder mode. It complements Ente Photos ingestion; it does not replace it. Scope is Android-only — no Apple-device workflow is proposed or assumed.

Evidence legend: `[official]` = the project's own documentation or release notes (URLs named below; curated from the task's source list, not re-fetched in this offline session); `[repo]` = homelab ADR/convention/skill or prior research; `[third-party]` = forum, vendor or community material, not independently verified. Unknowns are named explicitly instead of being filled with guesses.

## Quick path

1. Treat Syncthing as **Android → homelab file transport**, never as the photo library. Keep Ente Photos as the ingestion/photo engine.
2. Use the alternatives table to see why each other option is a different category (backup, file cloud, one-shot copy, or platform-gap evidence) rather than a drop-in transport replacement.
3. Separate **in-transit** protection (BEP over TLS 1.3; always on) from **at-rest** protection (normal folders are not encrypted by Syncthing; beta untrusted folders are).
4. For Android, the upstream app is archived; Syncthing-Fork is the active continuation. Battery/background behavior is forum-only evidence — verify on-device if it ever becomes a decision input.
5. This is a curated reference only. No upload tool, endpoint, token, manifest or first-party file-ingest code is manufactured here; deployment shape lives in `docs/guides/syncthing-deployment.md`.

## Details

### What Syncthing actually is

| Aspect | Finding | Evidence class and source |
| :--- | :--- | :--- |
| Implementation | Go, MPL-2.0 | `[official]` `https://github.com/syncthing/syncthing/blob/main/README.md` |
| Wire protocol | BEP block protocol over TLS 1.3; certificate fingerprints are Device IDs | `[official]` `https://docs.syncthing.net/specs/bep-v1.html` |
| Identity | Ed25519 keypair, self-signed certificate, Device ID = SHA-256 of the certificate encoded in base32; static, local and global discovery modes | `[official]` `https://docs.syncthing.net/dev/device-ids.html` |
| Relays and discovery | Relays preserve end-to-end content encryption but can see IP addresses, device IDs and traffic volume; global discovery and relay use are **on by default** | `[official]` `https://docs.syncthing.net/users/relaying`, `https://docs.syncthing.net/users/security` |
| Folders at rest | Normal folders are **not** encrypted at rest by Syncthing. Beta untrusted/encrypted folders encrypt file data, metadata and names, but **not** folder ID, label or sizes; the receiving side needs `Receive Encrypted`, and content is read back with `syncthing decrypt` | `[official]` `https://docs.syncthing.net/users/untrusted` |
| Phone clients | Upstream documentation states Syncthing has no official iOS app; the official `syncthing-android` repo was archived 2024-12-03 | `[official]` `https://docs.syncthing.net/users/faq.html`, `https://docs.syncthing.net/users/contrib.html` |
| Android runtime behavior | Battery use and background-execution behavior are forum-only reports; no official numbers are established here | `[third-party]` forum reports, unverified; treat as a question, not a fact |

### Alternatives compared

"Self-host" means under this homelab's control; "E2EE at rest" means content encrypted on the storage device, distinct from TLS in transit.

| Option | License / language | Self-host | Mobile | E2EE at rest | Fit here | Evidence class |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Syncthing** | MPL-2.0, Go | Yes — own devices, optional own relay | Android via upstream app (archived) or Syncthing-Fork | No for normal folders; beta untrusted folders only, with metadata leakage noted above | Strongest transport fit: device identity, block protocol, no vendor cloud; not a photo library | `[official]` sources above |
| **Syncthing-Fork** | MPL-2.0 | Yes — Android endpoint to your own Syncthing devices | Android; active release v2.1.7.0 dated 2026-10-21; deletions propagate | Same upstream beta limitation; fork-specific changes not verified (unknown) | Maintained Android path; deletion propagation matters for folder semantics | `[official]` project release notes (`https://github.com/Catfriend1/syncthing-android`) |
| **Möbius Sync** | Proprietary/commercial; details closed | Not established in retrieved pages | Commercial Apple-device app | Not established in retrieved pages | Listed only as evidence of the platform gap; excluded from this Android-only scope | `[third-party]` vendor information, details not retrieved |
| **Resilio Sync** | Proprietary; protocol closed | Not established in retrieved pages | Android and Apple-device apps | Encrypted folders offered | Convenient sync, but closed protocol and vendor dependency reduce auditability | `[third-party]` vendor documentation, not independently verified |
| **rclone + crypt** | MIT, Go | Yes — any local or object remote you own | CLI/server-side; no first-party phone auto-ingest | Yes — client-side E2EE via `crypt` | Strong for encrypted storage after ingest, not for phone-to-homelab auto-ingest | `[official]` `https://rclone.org/crypt/` |
| **Nextcloud** | AGPLv3+ | Yes | First-party mobile apps | Server-side encryption ≠ E2EE; optional E2EE app | Heavy app suite + DB for a transport-only need | `[official]` Nextcloud docs; `[repo]` `docs/research/floci-vs-opencloud.md` classification |
| **OpenCloud** | Apache-2.0, Go | Yes | First-party mobile apps | E2EE at rest **not established** in retrieved pages | File cloud, not an ingest engine; already assessed in this repo | `[official]` project docs; `[repo]` `docs/research/floci-vs-opencloud.md` |
| **rsync** | GPL | Yes | Server/CLI, not a phone sync client | No at-rest encryption; SSH protects transit only | One-shot/manual copy, not continuous ingest | `[official]` rsync documentation |
| **lsyncd** | GPLv2, described upstream as "needs new maintainer" | Yes | Server-side daemon, no phone client | No at-rest claim established | Maintenance risk; not a basis for a new ingest lane | `[third-party]` project README note |
| **Kopia** | Apache-2.0, Go | Yes | Backup tool, not a phone auto-ingest client | Yes — encrypted snapshots | Backup lane (complements ingest), not a replacement for it | `[official]` `https://kopia.io/`; `[repo]` `.agents/skills/storage/SKILL.md:44` |

### Why this does not replace Ente

- Syncthing exposes none of the photo-engine capabilities that matter here: **timeline, EXIF index, face or semantic search**. A synced folder is still just files.
- Default folder storage is plaintext at rest from Syncthing's perspective; the encrypted mode is explicitly beta and still exposes folder ID, label and sizes. That is a different guarantee from a photo store's own encryption story.
- The useful direction is Android → homelab transport. This reference manufactures no first-party upload path: no upload commands, endpoints, credentials or manifests are authored.
- Verdict: Syncthing (with Syncthing-Fork on Android) is the best transport in this niche; Ente remains the ingestion and photo layer. They are complementary, not substitutes.

### Unknowns / not established

- Android battery and background behavior: forum-only; no official figures, no on-device measurement in this task.
- Möbius Sync internals, self-hosting shape and encryption posture: closed details, not retrieved; the row exists only to delimit the platform gap.
- Resilio protocol and storage internals: closed; no independent audit is claimed.
- Nextcloud optional E2EE app: operational cost and backup implications not measured here.
- OpenCloud E2EE at rest: not established in the pages retrieved for this task; do not infer it from project license or mobile support.
- Syncthing-Fork's beta encrypted-folder behavior: assumed to inherit the upstream caveat; not separately verified.
- Upstream pages were not re-fetched in this offline session. Version and date claims (v2.1.7.0 / 2026-10-21, archive 2024-12-03) are from the project sources cited above; no other version numbers are asserted.
- No cluster state or deployment readiness was assessed here; see `docs/guides/syncthing-deployment.md` for the house shape.

## Checklist

- [ ] Android-only scope; no Apple-device workflow introduced.
- [ ] In-transit TLS and at-rest encryption kept as separate guarantees.
- [ ] Beta `untrusted` caveats preserved: folder ID/label/sizes still visible; `Receive Encrypted` + `syncthing decrypt` required.
- [ ] Maintained Android path recorded (Syncthing-Fork, including deletion propagation).
- [ ] Every non-obvious claim carries `[official]`, `[repo]` or `[third-party]`; unknowns stay named.
- [ ] No first-party manufactured upload or implementation artifact; curated reference only.
- [ ] No requirement derived from unrelated tokens in the source request.

## Next step

Read `docs/guides/syncthing-deployment.md` for the house deployment shape if a real workload ever becomes desirable. No deployment is authorized by this comparison; any such work starts with a workload decision review, not with manifests.
