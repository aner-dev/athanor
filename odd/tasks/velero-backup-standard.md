# Velero backup lane standard

Turn the live, proven Velero+Kopia plane into binding doctrine: one conventions
standard, one agentic skill, a de-provisioned decision gate in
`workload-decision-review`, and a coverage census that measures what is actually
backed up. Lane: `docs/velero-backup-standard`, base `forgejo/main` (`d2389371f`).

## Specs

- **S1** — Resume the in-flight Velero+Kopia ODD: *"estaba desplegando ese ODD,
  podes proseguir con eso? perdí la sesion donde estaba haciendolo."*
  The deployment half is already merged; what remains is the doctrine half.
- **S2** — Answer whether Velero is an infrastructure component at the level of
  Longhorn/Cilium/CNPG and therefore *"debería ser considerado siempre en todo
  deployment la backup strategy de velero y copia"*. Verdict required, with the
  tier distinction stated so a future reader cannot mistake a recovery
  capability for an availability dependency.
- **S3** — *"creo que requiere una extensión de la documentation y una vez
  creada esa extensión significativa en la documentation generar un OD de
  testing y verifying de todos los workloads del clúster que están missing una
  velero strategy"*. Two deliverables, ordered: standard first, census second.
- **S4** — *"crear la agentic skill de velero y el standard en docs conventions y
  ADRs documentation files de cómo approcheamos velero en el clúster"*. Three
  artifacts: skill, conventions standard, ADR status corrected.
- **S5** — *"porque y cuando usamos y debemos usar kopia? SIEMPRE que haya velero
  config kopia tambien? o no?"* The standard must answer the Kopia question in
  one unambiguous rule: cluster-wide capability, per-workload application.
- **S6** — Read the cluster's existing standard and recommend the mandatory rule
  set, enriched with upstream Velero docs and Kubernetes backup practice; do not
  invent a vocabulary the repo does not use.
- **S7** — Adopted rule shape: *hybrid* — declaration is the deployment gate,
  coverage is a periodic census, never a per-PR cluster gate. Stated as:
  *"Híbrido: declaración gate + censo periódico"*.

## Tasks

| ID | Specs | Route | Commit |
| --- | --- | --- | --- |
| T1 | S4, S5 | `docs/adr/082-velero-kopia-backup-plane.md` → Accepted + acceptance note (plane is live and proven; `Proposed` was false) | `docs(adr): accept Velero+Kopia backup plane on live proof` (`51e2e97f`) |
| T2 | S2, S5, S6, S7 | new `docs/conventions/backup-lanes.md`: R1-R9, gates, Kopia capability-vs-application, RPO/RTO classes, what Velero does not cover, open drift with owners | `docs(conventions): add backup lane standard` (`583dfb0f`) |
| T3 | S4 | new `.agents/skills/velero-backup/SKILL.md`: verify plane, on-demand backup, restore drill, exclude a PVC, read a failure | `docs(skills): add velero-backup operator skill` (`9357dc8b`) |
| T4 | S2, S5 | rewrite the `PROVISIONAL` Velero verdict in BOTH tracked copies of the skill (`.agents/skills/` is the one Pi loads, `.opencode/skills/` is a divergent older copy) + §5.3 drift fixed (14:30 schedule, pilot scope) and pointer added | `docs(skills): resolve the Velero verdict in decision review` (`6da521c9`) + follow-up commit |
| T5 | S3 | new `odd/tasks/velero-backup-coverage.md`: census plan workload × PVC × declared lane × effective lane × gap | `docs(odd): open backup coverage census` (`62951e0e`) |
| T6 | S1, S7 | gates (`check-adr.sh` 7/7, `check-base-integrity.sh` PASS, kustomize 291/0, kubeconform 2485 valid/0 invalid), push, PR #904 | `—` |

## Log

**L1 — original request (verbatim).**

> kopia+velero
> estaba desplegando ese ODD, podes proseguir con eso? perdí la sesion donde estaba haciendolo.
> Recuerdo analizar una extensión de workload decision review agentic skill ya que tengo una duda es velero un infrastructure component al nivel de longhorn cilium clown 8 pg and that stuff y por lo tanto debería ser considerado siempre en todo deployment la backup strategy de velero y copia y si es así obviamente creo que requiere una extensión de la documentation y una vez creada esa extensión significativa en la documentation generar un OD de testing y verifying de todos los workloads del clúster que están missing una velero strategy y obviamente crear la agentic skill de velero y el standard en docs conventions y eight years documentation files de cómo approcheamos velero en el clúster
> porque y cuando usamos y debemos usar kopia? SIEMPRE que haya velero config kopia tambien? o no?
> estas, y demas preguntas, Able de responderlas satisfactoriamente.

**L2 — state recovered before writing (evidence, `forgejo/main` = `d2389371f`).**
The deployment half is merged: `uploaderType: kopia`, `deployNodeAgent: true`,
`fullnameOverride: velero`, schedule `30 14 * * *`, `tests/scripts/test-velero-kopia-plane.sh`
(fail=0 warn=1), `docs/guides/velero-kopia-verification.md`. The lane branches
(`fix/velero-*`, `pilot/velero-restore-proof`) are **not** ancestors of
`forgejo/main`: they landed squashed, so there is nothing to resume in git. The
principal checkout is stale (`main` = `38146a2f0`) and dirty; every statement in
this document was verified with `git show forgejo/main:...`, never from that tree.

**L3 — research findings that shaped the rules (S6).**
1. With `default-volumes-to-fs-backup=true`, a volume in
   `backup.velero.io/backup-volumes-excludes` is **not skipped: it falls back to
   snapshot**. Real byte-level exclusion happens at resource level
   (`velero.io/exclude-from-backup=true` on PVC/PV) or via `volumePolicies`.
   The harness invariant that demands that label on every CNPG PVC is therefore
   correct, and a pod-annotation-only exclusion would be a false pass.
2. "Offsite" is currently a fiction: RustFS is one replica on a
   `local-path-retain` PVC on the same `nvme0n1` as Longhorn and the repos.
   Kopia→RustFS protects against deletion and corruption, not against losing the
   disk or the host. ADR-047 claims an offsite mirror with no implementing
   manifest. Recorded as a finding with its own owner, not fixed here.
3. The plane fails silently: 22 of 23 daily backups failed and nothing alerted.
   A backup plane without a "zero successful backups in 24h" alert is a plane
   that is off without saying so.
4. Velero does not back up CRDs (vendored in git), SOPS secrets (git), state
   outside Kubernetes (OpenBao seal keys, `machine.kdbx`, `~/.engram`), or the
   storage substrate. Every exclusion needs a named owner.

**L4 — tier verdict (S2).** Velero is **extended** tier (ADR-067), not core:
Cilium/Longhorn/CNPG are availability dependencies (without them the workload
does not run); Velero is a recoverability capability (without it the workload
runs and cannot be recovered). Making Velero mandatory like Cilium is the wrong
gate. The mandatory gate is the **backup verdict**: who owns this workload's
bytes, and by which lane they are recoverable.

**L5 — Kopia verdict (S5).** Kopia is not a product deployed alongside Velero;
it is Velero's file-system-backup uploader, embedded in the server binary and the
`node-agent` DaemonSet. `uploaderType: kopia` + `deployNodeAgent: true` is
cluster capability and is always on. Application is per workload and has three
valid outcomes (Barman / Kopia-Velero / snapshot-only-none) plus one forbidden
one (double backup, ADR-082 decision 1 "no byte backed up twice"). CSI snapshots
are rollback inside the same failure domain, not backup.

**L6 — owner decision (S7).** Hybrid adopted: R1 (declaration) is the deployment
gate; R2-R9 are verdict criteria; coverage is measured by a periodic census that
opens gaps, never by a live-cluster gate on every workload PR. Rationale: the
census keeps review weight off app PRs and avoids forcing backups of
re-downloadable media, which ADR-047 already forbids.

**L7 — gates on the rebased branch (2026-11-25, base `46deb182e`).**
`scripts/check-adr.sh --base forgejo/main` 7/7 PASS over 143 ADR files.
`scripts/check-base-integrity.sh --base forgejo/main --all` PASS (ancestry at
`46deb182e`, tree-drift clean, 6 ahead / 0 behind). `scripts/validate-kustomize.sh`
PASS 291 / FAIL 0. `scripts/validate-kubeconform.sh` 2485 valid / 0 invalid / 0
errors, per-overlay FAIL 0 — recorded honestly: the first invocation of the same
command reported `Errors: 1` at bundle level while every overlay was already
`PASS`, and two consecutive re-runs came back clean; no manifest is touched on
this branch. Six commits, all GPG-signed `G` with `Signed-off-by`.

**L8 — delivery shape (S7, review budget).** One PR, not chained: the census
document links `docs/conventions/backup-lanes.md`, so splitting would publish a
dangling reference into `main`. Slice boundary recorded inside the single PR: the
six commits are the review units (tracker → standard 154 lines → ADR 11 lines →
skill 137 lines → verdict + guide drift 12 lines → census 107 lines), 540 docs
lines total with zero runtime behavior. The `commit slice` warning the harness
prints compares against the stale local `main` (`38146a2f0`), not `forgejo/main`;
the real diff is `git diff --stat forgejo/main...HEAD`.

**L9 — what this track does NOT close.** Coverage is still one namespace; there is
no "zero successful backups in 24h" alert (R7 unimplemented); the object store
shares the node's single NVMe (ADR-047's offsite mirror has no manifest). The
first two are the census track's work, the third belongs to a storage lane.

**L10 — two things the first pass missed, fixed in a follow-up commit.**
1. **The skill exists twice.** `.agents/skills/workload-decision-review/SKILL.md`
   is the copy Pi actually loads (it appears in the session skill registry);
   `.opencode/skills/workload-decision-review/SKILL.md` is a divergent older copy
   (v0.3.0 "experimental", 271 differing lines). Editing only the second copy left
   the *effective* skill telling reviewers that "Velero engine detail belongs to
   the velero worktree" — the exact stale claim this track exists to kill. Both
   tracked copies are now updated. The duplication itself is pre-existing debt and
   is NOT resolved here; it needs its own decision (which tree wins) before the
   two strands drift further.
2. **`rg` silently skips dotted directories here.** `.agents/`, `.opencode/` and
   `.config/` are hidden, so a plain `rg 'stale text'` over the repo reports clean
   while every skill file goes unswept. The stale-reference sweep needs `rg -uu`;
   without it, the first pass "verified" that nothing else was stale and was
   wrong by omission. Worth promoting into the tooling convention.
