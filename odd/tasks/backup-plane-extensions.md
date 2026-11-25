# Backup plane extensions: engine anatomy, kopiur, Kopia UI

Answers "what is Kopia, really", evaluates deploying the `kopiur` operator, and
decides whether any Kopia UI should run against the Velero repository. Output is
two research documents, one ADR, one added rule, and one mechanical correction to
the storage guide.

Lane: `docs/backup-plane-extensions`, stacked on `docs/velero-backup-standard`
(PR #904): the ADR and the rule cite `docs/conventions/backup-lanes.md`, which
only exists there. Parent merges first, then this rebases onto `forgejo/main`.

## Specs

- **S1** — owner question (verbatim): *"que es kopia en si? arquitectural funcional
  didáctica inventoría porque entiendo lo que es velero no un Kubernetes
  controller para la Kubernetes metadata para que un gitten workload sea
  completamente reespineable desde cero si se destruye. Pero, para que necesitamos
  copia? es como un engine más de low level que velero usa como una suiz knife con
  ciertas features y capabilities mecanísticas que hacen el trabajo más fácil? o no
  es necesariamente inferior en términos de jerarquía a velero y es un sibling en
  esos términos de jerarquía?"* — the record must answer the hierarchy question
  explicitly, not describe features only.
- **S2** — owner question (verbatim): *"investigación y análisis y añadir a la
  documentación sobre el ROI de desplegar este operator de copia es Rust based lo
  que ya es un una interesante característica es performance pero es quizá over
  engineering o no es necesario"* (kopiur, `github.com/home-operations/kopiur`).
  The ROI verdict must be explicit and conditional, never "it depends".
- **S3** — owner question (verbatim): *"tiene kopia project itself una UI? y crear
  una documentation research de esto e incluso podríamos crear una ADR para decidir
  si o no activar la UI de copia"* — answer whether the UI is first-party, and
  record a binding decision.
- **S4** — owner stated the trust argument to be tested, not assumed: *"Home
  Operations parece ser un proyecto centrado bastante en los HomeLab … me genera
  cierta confianza que sea un proyecto de Home Operations"*. The research must
  separate that org's *process* credibility from *data-durability* track record.
- **S5** — every technical claim carries a source (URL) and, where a version
  matters, the version. Claims about the live cluster are measured, not recalled.
- **S6** — one home per grain: research docs hold evidence and analysis, the ADR
  holds the binding decision, the convention holds the rule. No document restates
  another's substance.

## Tasks

| ID | Task | Specs | Risk |
| --- | --- | --- | --- |
| T1 | This document, commit #1 | — | none |
| T2 | `docs/research/kopia-engine-architecture.md` — the four storage layers, encryption envelope, CLI vs repository-server modes, how Velero composes it (embedded Go library, patched fork, per-namespace repositories, DataUpload path), the hierarchy answer, the snapshot-vocabulary trap, the version-skew consequence | S1, S5, S6 | none |
| T3 | `docs/research/backup-plane-extension-roi.md` — kopiur (CRDs, implementation, footprint, coexistence) and both Kopia UI options, with verdicts, flip conditions, and the home-operations credibility analysis | S2, S3, S4, S5 | none |
| T4 | `docs/adr/146-single-writer-backup-plane.md` + INDEX row — the decision both rejections fall out of | S2, S3, S6 | none |
| T5 | Add R10 (one writer and one maintenance owner per repository) to `docs/conventions/backup-lanes.md` and reference the ADR | S6 | item 3 — the convention is binding doctrine other skills cite; a wrong rule is worse than no rule |
| T6 | Precision fix in `docs/guides/storage-management.md` §5.3: Velero creates one Kopia repository **per namespace** under the BSL prefix (`velero/kopia/<ns>`), measured live; the single-prefix statement only concerns the BSL | S5 | none |
| T7 | Gates (`check-adr.sh`, `check-base-integrity.sh`), slice commits, then wait for the parent PR to merge before opening this PR | S5 | none |

## Log

**L1 — owner request (verbatim, two messages, condensed to the four numbered
asks).** "1: deduplicá el skil, resolvamos esa deuda y todas las deudas ahora.
2: que es kopia en si? … 3: https://github.com/home-operations and
https://github.com/home-operations/kopiur una research y análisis y añadir a la
documentación sobre el ROI … 4: kopia UI https://github.com/kopia/htmlui
https://github.com/joachimdalen/kopia-alternate-ui tiene kopia project itself una
UI? … incluso podríamos crear una ADR para decidir si o no activar la UI".

**L2 — live measurements taken before writing (2026-11-25, read-only).**
`kubectl get backuprepository -n velero` returns **two** Kopia repositories,
`headplane-default-kopia-knk6d` and `headscale-system-default-kopia-vfngs`, both
`Ready`, each with a distinct `volumeNamespace`. `BackupStorageLocation/default`
is `Available` with prefix `velero`. This settles S5's cluster claims and corrects
the impression that the plane uses one repository: repositories are per namespace,
the *bucket prefix* is what is shared.

**L3 — the decisive finding for S3.** Velero 1.14 does not use upstream Kopia: it
pins a patched fork (`github.com/kopia/kopia v0.16.0` replaced by
`github.com/project-velero/kopia`, pseudo-version dated 2024-04-17). Upstream is
at 0.22.x. Kopia's compatibility promise covers reading "current and at least one
previous version" and it refuses to mutate repositories it cannot safely handle —
so any UI today means running a 2024 binary as a second write-capable client, or
accepting a six-minor version skew on the recovery repository.

**L4 — what the two rejections have in common.** Both add a second writer (kopiur:
its own repositories plus its own maintenance lease; Kopia UI: a `kopia server`
that is a full read-write-delete client) to a plane whose safety currently rests
on a single writer. That is why they are recorded as one ADR about a single
invariant, instead of two unrelated "no"s.

**L5 — scope note.** Nothing here deploys anything. The ADR records a decision and
its revisit triggers; the research documents record evidence. No manifest, no
chart, no live mutation.

**L6 — delivery shape and gates (2026-11-25).** Four commits, slice boundary as
follows: tracker (58bb31199) · engine research (5196c4ac0) · ROI research
(392ebe334) · ADR-146 + R10 + guide precision (ccfae427b). `scripts/check-adr.sh
--base docs/velero-backup-standard` PASS 7/7 over 144 ADR files / 142 INDEX rows,
with ADR-146 checked for NNN uniqueness and INDEX-vs-file consistency. **No PR is
opened yet on purpose:** this lane is stacked on `docs/velero-backup-standard`
(PR #904) because ADR-146 and R10 cite `docs/conventions/backup-lanes.md`, which
only exists there; a PR now would publish a dangling reference. Sequence: #904
merges → this branch rebases `--onto forgejo/main` → PR opens.
