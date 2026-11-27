# cloud-exit-transport

Three deliverables approved in one turn: the rclone transport harness, the backup-class
taxonomy that decides which classes need an offsite leg, and the curated cloud-exit guide
with its human-facing step-by-step.

## Specs

**S1 — rclone harness (authorized: "te aturozio para todo el harness de rclone, ejecucion e
integracion, ejecutá").** rclone is transport, never a backup plane (ADR-082). Deliver four
artifacts: `docs/conventions/cloud-storage-transport.md` (binding rule, `T#` id space),
`.agents/skills/rclone-transport/SKILL.md` (operator procedure), `scripts/cloud-transport.sh`
(argv allowlist wrapper), `tests/scripts/test-cloud-transport.sh` (by-effect invariants).
The wrapper MUST refuse every destructive verb in code, not prose. Every unattended
invocation MUST carry `--ask-password=false` and `--error-on-no-transfer`. Quoted user
statement: "no quiero pasar con texto o tener comandos al vuelo de rclone sino a Genic
Skills incluso conventions y harness".

**S2 — backup classes.** Quoted: "crear una categorizacion de la media para los backups [...]
fotos de mi celular [...] media. Torrent [...] películas, música, cómics, mangas [...] y
también el otro backup que es como velero, que es lo más machine data, Kubernetes Oriented
y Disaster Recovery [...] no sé si estoy olvidando una cuarta, e incluso más, quinta,
sexta [...] es relevante para decidir que free tiers de cloud providers usamos". Deliver a
closed class list with, per class: what it holds, RPO, RTO, whether an offsite leg is
mandatory, expected size, and which mechanism owns it. The list must be **closed** (an
unknown artefact must map to a class or be refused), because an open list is how a workload
ends up unclassified and uncovered.

**S3 — free-tier stacking.** Quoted: "aprovechar free tier eternas de varios cloud providers
así puedo usar 10 gig de uno 10 gigas del otro y así ir estirando mi free tier y pagar lo
menos posible". The answer is constraint-bound, not preference-bound: sharding by **class**
across providers is legal; sharding **inside one dataset** is not, because no single restore
can reassemble it. State the rule and the arithmetic, including the fact that stacking
multiplies credentials and failure modes while the aggregate ceiling stays tiny.

**S4 — cloud-exit documentation.** Quoted: "TODO lo de 'wipe whatsapp/facebook data'
integralo en .md files y tambien crea 'human guide.md' para eso, asi me explicas toda la
reserach curada y vendoreada y el step-to-step plan para borrar y migrar toda esa data".
Deliver `docs/guides/cloud-exit-data-export.md` (curated, vendored research: click-paths,
gates, grace periods, the three ordering inversions, legal route status) and
`docs/guides/cloud-exit-human-guide.md` (the step-by-step a human follows, in the human's
language register, ordered by irreversibility). Deletion is never automated; the guide must
say so and say why.

**S5 — Ente free tier as the offsite leg (revised by L5).** Quoted: "no tengo problema
que mis fotos vivan en servers de ente.io para aprovechar su free tier, esa es la gracia de
usar free tier cloud providers, servidores ajenos pero confiables, no servidores como
google que ven toda mi data". The 10 GB hosted plan is legitimate here **because Ente is
end-to-end encrypted**: the vendor holds ciphertext only, so "administered by someone else"
does not mean "visible to someone else" — which is exactly the property Google fails. The
design is not either/or but two silos: the self-hosted instance (ADR-149) is the primary
library with no quota; the hosted free tier holds a **selected subset** offsite as class 2's
offsite leg, at $0. Constraints to state: it is a **selection budget, not a mirror** (10 GB
covers the irreplaceable subset, never the library); a photograph lives in one silo unless
deliberately duplicated; and because E2EE makes the offsite copy unreadable without the
master/recovery key, that key belongs to class 4 (identity plane) and must itself be backed
up offsite and air-gapped — offsite ciphertext with an unverified key is a false clean. Do
not assert plan details beyond the owner's own statement; terms are confirmed at signup.

## Tasks

| ID | Spec | Route | Outcome |
| --- | --- | --- | --- |
| T1 | S1 | worker | convention + skill + wrapper + test |
| T2 | S2, S3, S5 | worker | `docs/conventions/backup-classes.md` |
| T3 | S4 | worker | two guides, researched and dated |
| T4 | all | parent | gates, commit slices, PR |

## Log

L1 — "te aturozio para todo el harness de rclone, ejecucion e integracion, ejecutá." +
the taxonomy request + "TODO lo de 'wipe whatsapp/facebook data' integralo en .md files y
tambien crea 'human guide.md'".
L2 — Prior session evidence (Engram 2491/2488/906): `odd/tasks/cloud-exit-wipe.md`,
`docs/guides/cloud-exit-data-export.md` and `odd/tasks/rclone-data-plane.md` were never
committed; only `docs/guides/ente-backup-strategy.md` reached main. T3 re-creates what was
lost rather than re-deriving it.
L3 — Explorer evidence for S1 (rclone v1.76.0): no `--read-only` flag and no subcommand
allowlist exist, so the wrapper is the only in-code guard; `--immutable` explicitly permits
deletion, so credential capability is the only structural append-only; `--error-on-no-transfer`
gives exit 9 and is the anti-false-clean control; R2 = `s3` backend with `provider=Cloudflare`,
`region=auto`; B2 = native `b2` backend where delete hides versions unless `--b2-hard-delete`;
Hetzner Storage Box is SFTP port 23 with no S3 endpoint and no server-side copy.
L6 — T1 deviation ruled ACCEPTED. S1 asked for `--error-on-no-transfer` on every unattended
invocation; T1 injects it only on `copy` and pins that in the test. The reason is correct and
overrides the literal spec: rclone applies that flag on the success path of every command, so
`check`, `lsjson`, `size` and `version` would exit 9 on every *clean* run — a read verb whose
exit code is always 9 teaches operators to ignore exit codes, which is how the false clean
comes back. Spec S1 stands amended by this entry; the rule's intent (never let a no-op report
success) is satisfied where a no-op is possible, i.e. on the verb that transfers.
L5 — Requirement correction from the owner: photos MAY live on ente.io to use the 10 GB free
tier; the objection to Google was visibility, not custody, and Ente is end-to-end encrypted.
S5 rewritten above as two silos, with the recovery-key consequence. T2 keeps its route and
changes its content.
L4 — Explorer evidence for S4: Ley 21.855 (Diario Oficial 2026-11-23) postponed Ley 21.719
from 2026-12-01 to **2027-10-15**; today's operative law is Ley 19.628 (art. 12, art. 16
habeas data); FTC click-to-cancel vacated 2025-07-08; DSA findings preliminary. Three
ordering inversions: X revokes OAuth before deactivating, Apple signs out of all devices
before deleting, WhatsApp's delete destroys the Google Drive backup. WhatsApp grace is 0,
Instagram measured 13 clicks / 11 screens (CHI '26), >1/3 of attempts never complete
(Schaffner CSCW 2022).
L7 — Citation repair. S5 above carried `ADR-146` for the self-hosted Ente instance. That is
wrong: `docs/adr/146-split-dns-for-tailnet-internal-names.md` is split-DNS, and the Ente
deployment vehicle is `docs/adr/149-ente-photos-deployment-vehicle.md`. The false citation
was in this spec, the T2 writer caught it while writing `docs/conventions/backup-classes.md`,
and it is corrected to ADR-149 here. Every other ADR reference in this document stands
(ADR-082 for rclone-as-transport).
