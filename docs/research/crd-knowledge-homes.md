# CRD knowledge homes: schemas, snippets, contracts

Evidence for ADR-148. Reviews the idea that started before the agentic workflow —
hand-written JSON snippet files standardising every CRD of the cluster, doubling as
a structured record of each CRD's global contract — against what the repo has
today, and against the Velero/Kopia plane and the rest of the cluster.

Measured 2026-11-25 on `forgejo/main` (`66a047dd3`). No cluster mutation.

## 1. The idea and why it was right for its era

With manifests edited by hand in an editor, two costs repeated daily: retyping
boilerplate, and re-deriving each CRD's shape from memory. A JSON snippet per CRD
solved both at once — the editor completed the skeleton, and the snippet file
*wrote down* the contract as a side effect. Snippets and documentation were the
same artefact, which is why the plan felt elegant.

Both halves of that premise changed. The boilerplate is now produced by a skill
that reads the chart or CRD at runtime, and the contract is checked by a validator
that consumes the API authority's own JSON schema. Neither wants a human to
maintain a third copy.

## 2. The three homes that exist today

| Knowledge | Home | Produced by | Consumer |
| --- | --- | --- | --- |
| Machine field truth / validation | `schemas/<group>/<kind>_<version>.json` — 42 files, 16 groups, datree layout | `scripts/vendor-crd-schemas.sh` (generated, never hand-edited) | `scripts/validate-kubeconform.sh:69` (`-schema-location='schemas/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'`, hermetic, no remote fallback) + `scripts/check-schema-coverage.sh` |
| Boilerplate / authoring moat | `.agents/skills/<skill>/assets/*.json` and `.opencode/skills/<skill>/assets/*.json` | hand-written, **per skill**, ADR cited in each snippet's `description` | the skill that owns the kind (`helmrelease-baseline`, `app-template-workload`, `storage`) |
| Human contract, in prose | `docs/conventions/kinds/*.md` | hand-written | a human reading before authoring, and a skill that links it |

Two adjacent artefacts, deliberately separate from all three:

- `.fluxschema.yml` — a **second opinion** (SIGNAL) tool catalog pinned by tool
  version, layers `default` + `ecosystem`, read by `scripts/validate-fluxschema.sh`.
- `infrastructure/crds/**` — vendored CRD **manifests** (13 Velero, 6
  external-snapshotter, gateway-api, flux-operator), needed because `upgradeCRDs:
  false` makes GitOps the CRD owner. Its `README.md` is **0 bytes**.

## 3. Four measured defects

1. **The deprecated monolith is still here.** `docs/conventions/skill-snippet-assets.md`
   states the rule — *"Snippets live with the skill that owns them, never in a
   shared monolith"* — and instructs: `.opencode/skills/_shared/snippets.md` (the
   891-line all-CRD dump) "is deprecated: migrate per skill, then delete". The file
   is still present at **892 lines**. The migration was declared, not completed.
2. **A machine-local artefact is committed.** `.yamlls.json` is tracked and its 23
   entries all point at `file:///home/aner/.config/nvim/schemas/...`. Any other
   machine gets a broken editor config from `main`, and the file is regenerated
   from `$HOME` by `mise/tasks/cluster/schemas-sync`.
3. **Vendored field indexes have drifted.** Three upstream skills carry
   `assets/schemas/*.fields.txt` — `gitops-knowledge` (16), `gitops-cluster-debug`
   (19), `gitops-repo-audit` (19) — and `gitops-knowledge/SKILL.md:21,51` cites
   `helmrelease-helm-v2.fields.txt`, which is absent from that skill's own set.
   Three copies of the same knowledge, one of them already wrong. They are
   vendored from `ghcr.io/fluxcd/agent-skills` v0.3.0, so the fix is upstream, not
   a hand edit here.
4. **The prose home is nearly empty.** `docs/conventions/kinds/` holds a README and
   two Helm files. Of the 16 groups with vendored schemas, the families with a real
   written contract are Helm (kinds/), Cilium
   (`design-cilium-policy/references/`) and VictoriaMetrics
   (`docs/conventions/vm-crd-standard.md`). Everything else — CNPG, ESO,
   cert-manager, trust-manager, snapshot.storage, Longhorn, Velero, the Flux
   toolkits — has none.

## 4. Why a hand-maintained repo-wide directory fails now

- **It duplicates a generator.** `schemas/` is produced from upstream and
  regenerated on demand; a hand copy would be a second snapshot with no owner.
  `docs/conventions/verifier-registry.md:32` names the failure plainly: *"It cannot
  prove the schema matches the live CRD — a stale vendored schema passes."*
- **It competes with runtime lookup and loses.** ADR-065 §2 requires reading the
  chart *at its pinned version* rather than a vendored snapshot, because a snapshot
  "buys zero independence while decaying against pinned chart versions". A snippet
  fixed at authoring time is the same trade.
- **The scope question has no good answer.** "Every CRD in the cluster" is not a
  closed set and not what CI needs. The repo needs the CRDs it *renders*; the
  cluster runs many more that no overlay ever contains.

## 5. What the Velero/Kopia plane shows

`schemas/velero.io/` holds exactly one file: `schedule_v1.json`. That is the
design working, not a gap. `Schedule` is the only Velero CR the repo renders —
`Backup`, `Restore`, `PodVolumeBackup` and `BackupRepository` are created at
runtime by Velero itself, never by a kustomize overlay, so they never enter the
kubeconform pass. The coverage checker enforces precisely this contract: every
rendered `(group, kind, version)` must have a vendored schema, and an exception
must be a recorded accept.

Corollary the standard already states (`docs/conventions/backup-lanes.md` R5):
the *behavioural* proof for the backup plane is not a schema at all — it is
`tests/scripts/test-velero-kopia-plane.sh` plus a restore drill. Schemas validate
shape; they never prove a restore.

## 6. The remaining gap, and the cheapest thing that closes it

Nothing today answers, for most kinds: *"what do we always do with this kind, and
why?"* That is a human question, and its home exists and is nearly empty.

The cheapest artefact is one prose file per kind under
`docs/conventions/kinds/`, which:

- cites the ADR that decided the repo's opinion,
- **points** at `schemas/<group>/…json` for field truth (grep, offline,
  deterministic) instead of restating fields,
- names `kubectl apply --dry-run=server` as the behavioural check — required
  because schemaless CRDs make `kubectl explain` lie
  (`odd/tasks/victoriametrics-foundation.md:548`),
- carries no generated content, so nothing rots.

Order of authority when the two disagree: the vendored schema wins on *shape*, the
server-side dry-run wins on *behaviour*, and neither wins on *policy* — that is the
ADR's job.

## References

- `docs/conventions/skill-snippet-assets.md` — per-skill snippets rule, monolith deprecation
- `docs/conventions/kinds/README.md` — the prose home
- `docs/conventions/verifier-registry.md:32` — why a stale vendored schema passes
- `docs/adr/065-retire-vendored-upstream-values.md` §2 — runtime lookup over vendored snapshots
- `docs/adr/148-three-homes-for-crd-knowledge.md` — the decision this supports
- `scripts/validate-kubeconform.sh`, `scripts/check-schema-coverage.sh`, `scripts/vendor-crd-schemas.sh`
- `odd/tasks/vendor-crd-schemas.md`, `odd/tasks/ci-hermetic-schemas.md` — how `schemas/` was built and grown
- `odd/tasks/victoriametrics-foundation.md:548` — schemaless CRDs defeat `kubectl explain`
