# Monorepo `src/` Lane + Flux Topology — Draft Rationale (UNCHUNKED)

> **Status:** DRAFT — 2026-10-12. Single-file brain dump to preserve session
> rationales. **Do not treat as normative.** Planned chunking (pending):
> ADR-074 (decisions), `src/AGENTS.md` (lane rules), runbooks (layer-05 fix,
> ArtifactGenerator rollout), app pilot (`src/voice-notes/`).
> Related: AGENTS.md (`no application code` rule under amendment), ADR-053/055
> (ADR lifecycle/governance), ADR-067 (core vs extended tiers), ADR-072
> (overlay contract).

## D1 — `src/` lane approved (pattern, not yet implemented)

Adopt a top-level `src/<app>/` lane for first-party software-engineering
projects alongside the GitOps tree. Flux never references `src/` (no
Kustomization path overlaps it — verified: layers point at `./apps`,
`./infrastructure/...` only).

Precedent: Flux official "repo per app" pattern (`src` + `deploy` in one
repo, fluxcd.io/flux/guides/repository-structure); Flux best-practices
checklist (monorepo split via ArtifactGenerator). Typical homelab repos are
manifests-only because they ship third-party charts — this repo is crossing
into dev-team-of-one, hence the lane.

Lane rules (for `src/AGENTS.md`): path-filtered CI per app
(lint→test→build→push OCI); exit contract per app (digest-pinned image +
operator README + declared resources); single OCI registry (Forgejo first);
no secrets in code; per-app nested AGENTS.md.

## D2 — 5-layer topology PRESERVED (do not merge to 3)

Decision: keep `01-crds → 02-core → 03-extended → 04-configs → 05-apps`.
Considered and rejected: merging core+extended, deleting configs.

Evidence (2026-10-12, repo + live cluster reads):

1. Core vs extended is a real substrate/capability split (core = Cilium CNI,
   storage, security, system; extended = Blocky, headscale-operator,
   observability). Merging weds CNI health to dashboard health and
   contradicts Accepted ADR-067.
2. Merging does NOT reduce churn: same bytes rebuilt per commit, fewer but
   bigger builds, coarser red/green. ~20 small reconciles/hr vs ~12 big ones
   — same work, worse failure granularity.
3. Rename/merge cost is concrete: `athanor.io/layer` is consumed by the
   CCNP zero-trust baseline policy, `scripts/check-namespaces.sh` CI gate,
   and label-taxonomy docs. Topology edits with `prune:true` are
   delete-and-recreate on live workloads.
4. `infrastructure/configs/` is nearly empty (only storage kustomization) —
   noted as future cleanup, not justification for surgery now.

Revisit in ~6 months with reconcile-duration data.

## D3 — OCI-artifact-per-layer REJECTED

Proposal "one OCI artifact per layer" (existing orphan
`clusters/athanor/sources/*-oci.yaml`) is non-standard for first-party
content. Reasons: registry becomes control-plane SPOF; digest-per-layer
kills commit traceability (`main@sha` → opaque digest); perpetual
tar→push→tag→GC pipeline to replicate what Git gives for free; orphans
already show the entropy (tag `latest` vs ADR-015 pinning, stale host
`forgejo.homelab.internal` vs live `forgejo.athanor.local`).
Disposition: delete orphans in a separate cleanup commit (needs user OK).
OCI **is** the standard lane for app images (`src/` → image → Flux image
automation). Controllers for that are already installed.

## D4 — ArtifactGenerator adopted as PHASE 2 (after topology stable)

Available live: `artifactgenerators.source.extensions.fluxcd.io` +
`externalartifacts.source.toolkit.fluxcd.io` CRDs present in-cluster;
`source-watcher` in FluxInstance components. `flux-instance.yaml` needs NO
changes.

Design: one ArtifactGenerator per layer path off the single `flux-system`
GitRepository → ExternalArtifact per layer → each Kustomization repoints
`sourceRef` GitRepository→ExternalArtifact. Effect: `src/` commits touch no
artifact (zero rebuilds); `apps/` changes rebuild only layer-05. Rollout one
layer at a time (apps first — highest churn), rollback = revert sourceRef.
Trigger: after layer-05 green + topology decision recorded. Optional metric:
reconcile durations via `flux get` before/after.

## D5 — INCIDENT: layer-05-apps False (BLOCKER, pre-existing)

Live read 2026-10-12: `layer-05-apps` False for ~57d —
`kustomize build failed ... Namespace.v1/forgejo` duplicate id. NO new app
deploys through layer-05 until green. Fix is a separate incident track;
nothing applies live without explicit user authorization (`prune:true`).

## D6 — voice-notes v1 decision (pilot app for the lane)

Single FastAPI image with `faster-whisper` embedded (one pod, no sidecar):
`GET /` (record/upload page) + `POST /upload` (audio → transcript →
background LLM → `.md` with frontmatter to vault). Python chosen (user has
data-eng Python; whisper bindings are Python-native; Litestar/Flask/Django
assessed — FastAPI wins on upload+BackgroundTasks+Swagger). Go explicitly
deferred to a later rewrite project. n8n deferred to phase 2 (branching
logic only). No Speakr/Meetily/Voicebox (wrong shape: platforms/desktop/TTS
vs thin ingest). `speakr-mcp`/`voxmd`/`voicelog` claims from the DeepSeek
prompt are UNVERIFIED — treat as hallucinated until URLs provided.

## D7 — Phone ingress (two tracks)

Track A (now, no VPN): WhatsApp backlog (`.opus` via ffmpeg — whisper
handles it) exported to PC → upload over LAN. Track B (later): same endpoint
over TLS in LAN (`voice.homelab.local` — unify suffix vs headscale README's
`athanor.local`); off-LAN via Headscale + subnet router after its 4 gates
(public `server_url`, deSEC, remote login, CRD `dns.nameservers` support).
Browser mic requires HTTPS (secure context) — v1 may be upload-only.
Telegram-bot ingest kept as plan B.

## D8 — Sequencing (binding)

1. Fix layer-05 (incident, isolated). 2. ADR-074 + `src/AGENTS.md` + AGENTS.md
   line rewrite. 3. ArtifactGenerator rollout on stable topology. 4. `src/`
   lane + voice-notes pilot. 5. Image automation for own images. Never bundle
   topology edits with other changes.

## D9 — REVISITED 2026-10-12: OCI-per-layer under the closed/air-gapped goal

User intent: homelab should be 'closed and air-gapped in a certain sense'.
Re-rationalization (supersedes the blanket rejection in D3 for one aspect,
confirms it for another):

- Manifests are ALREADY internal: Flux syncs from Forgejo git on LAN
  (SSH), with a Codeberg mirror as recovery fallback. Pushing manifests to
  OCI buys zero closedness — wrong layer for the goal. Memorable form:
  *mudarlos a OCI es pasarlos de un armario interno a otro armario
  interno*: mismo perímetro, más maquinaria (pipeline, tags, GC, SPOF nuevo).
- The real external surface: workload images (docker.io/ghcr/quay), Helm/OCI
  charts (cilium from quay.io, 24h poll), Flux distribution (ghcr.io/fluxcd),
  DNS upstreams, model downloads.
- The 'air-gapped layer' program, by ROI: (1) egress default-deny +
  registry/chart allowlist on top of the existing CCNP zero-trust baseline;
  (2) internal registry as pull-through mirror for IMAGES (+ digest pinning
  per ADR-015, cosign verification where Flux supports it); (3) extend the
  existing chart-vendoring pattern (`cilium/base/charts/`); (4) git
  resilience already exists (Codeberg fallback + github-backup remote).
- Full air-gap (zero external at boot) judged not worth it single-node;
  'closed' (deny-by-default + mirror) gets ~90%.
- OCI-per-layer-manifests stays rejected; OCI-per-layer-IMAGES/charts is the
  correct lane. Open: is Forgejo registry enough, or Harbor/Zot for
  proxy-cache?

## D10 — Closed-homelab program, ROI-ordered (the 'air-gapped-ish' approach)

Goal (user): a serious homelab that is closed by default, air-gapped where it
pays, without the unmaintainable burden of a true zero-external boot.
Doctrine: full air-gap is a boolean few single-node homelabs can afford;
'closed' (deny-by-default + internal mirrors + pinned, verified inputs) gets
~90% of the benefit at ~10% of the cost. Each step below is independently
valuable and independently revertible — adopt in order, stop when the ROI
flattens:

1. **Egress default-deny + allowlist** (highest ROI). Extend the existing
   CCNP zero-trust baseline: only named registries, chart endpoints, DNS and
   update hosts leave the perimeter. This single step IS the closed posture;
   everything below deepens it.
2. **Internal registry as image mirror** (pull-through/proxy-cache).
   Workloads pull `registry.internal/*`; the mirror fetches upstream once.
   Pairs with ADR-015 digest pinning + cosign verification where Flux
   supports it. Turns every external image pull into an audited, replayable
   internal event.
3. **Generalize chart vendoring.** Cilium already vendors
   (`cilium/base/charts/`); extend to every Helm/OCI chart so deploys never
   depend on a live upstream at reconcile time.
4. **Source resilience (already owned).** Forgejo LAN git + Codeberg fallback
   + backup remote = manifests survive any single forge outage. No OCI
   needed (see D9 armario rationale).
5. **Input hygiene for the rest.** Pinned model versions on PVC (voice-notes
   case), locked upstream DNS, recorded allowlist exceptions with expiry.
6. **True air-gap boot (explicitly deferred).** Pre-seeded images, charts,
   models and distro with zero external at boot. Revisit only if a threat
   model demands it — cost is a standing mirroring machine, not a one-off.

Relation between the pieces: (1) is the wall; (2)+(3) are the pantry inside
the wall (nothing perishable fetched at mealtime); (4) is the backup door;
(5) is the guest list; (6) is bricking up the windows. The OCI lane from D3
lives exclusively in step (2) — images and charts, never own manifests.

## Open questions (carried)

- [ ] Registry: Forgejo container registry enabled and reachable from cluster?
   (`route-http-registry.yaml` exists — verify live.)
- [ ] Vault delivery: git-push from pod vs PVC+sync vs pull API?
- [ ] Code repo for `src/` apps: same homelab repo (lane) — CONFIRMED this doc;
   re-evaluate if a second dev appears (repo-per-team).
- [ ] Reconcile-duration baseline for ArtifactGenerator justification.
