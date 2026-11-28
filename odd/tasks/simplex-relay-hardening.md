# simplex-relay-hardening — backup, exposure decision and the messaging-pipeline source of truth

The SimpleX relay pair is deployed, observable and proven, but three questions are open and all
three are decisions rather than features: what happens when the relay's state is lost, whether the
relay should ever be reachable from the public internet, and what an external privacy ranking
actually says about the infrastructure we built. This plan produces the three documents and the one
ADR, with no cluster change.

Status: Active. Date: 2026-11-27 (last Status change).

Branch `docs/simplex-relay-hardening` from `forgejo/main` be979de74. Delivery: `single-pr`.
Test runner: `scripts/check-adr.sh, scripts/check-doc-links.sh, scripts/check-odd-plan.sh,
scripts/check-base-integrity.sh (all inline; docs-only lane, nothing reconciles)`.
Lane: none — docs and one ADR. No manifest, no PVC, no cluster mutation, so no validation lane applies.

## Specs

- **S1.** "ok, ADR de punta a punta no? tailent only + docs .md de audit de riesgos y demanda de
  exponer el servicio publicamente." — the exposure decision lands as an ADR (tailnet-only stays the
  decision for friend onboarding) **and** as a separate risk audit document that records the demand
  for public exposure and what it would cost, so the alternative is documented rather than silently
  dropped.
- **S2.** "simplex-chat necestia backup? hace el 'backup strategy analysis audit' completo y thorough.
  y crea la docs .md" — a complete backup-strategy audit for the relay state: what exactly is
  irreplaceable, what the existing lanes already cover, what a restore would cost in re-onboarding,
  and the restore-drill gate. Verdict first, evidence after; "not covered" is a legitimate verdict.
- **S3.** "tira 'transcription pipeline' de este video. Es ORO para toda la 'messagery pipeline' y
  'messaging apps', es de las mejores SSOT 'the hated one' youtube. y usalo para el analisis de todo
  el messagery pipeline infrastructure." — the video (The Hated One, *What is the most private
  messenger? I ranked every messaging app!*, 14:50, <https://www.youtube.com/watch?v=fkjY1usppkM>)
  is transcribed, distilled with its methodology intact, and then **applied**: each LINDDUN threat
  graded against this homelab's actual pipeline, including the places where the source's frame does
  not apply to an identity-anchored service.
- **S4.** The audit must not launder a ranking into a verdict. Where the source asserts something
  about self-hosting, decentralisation or metadata that our design contradicts, the contradiction is
  named; where our design is outside the source's scope, that is stated instead of scored.
- **S5.** No cluster mutation. This lane writes `docs/` and `odd/` only. Any remediation the audits
  find becomes a named task in a later lane, never an edit here.
- **S6.** Every claim about the deployed state is measured or cited with a path. Grades follow
  `~/sysadmin/docs/conventions/anonymity-threat-model.md` (E0–E3); a policy reading never becomes a
  pass. An unmeasured item is `unknown`, which is an honest verdict.
- **S7.** The backup verdict must be actionable in the repo's own terms: Velero schedule shape,
  `longhorn-strict-local` volume class, the ADR-131 lifecycle class of each PVC, and the ADR-152
  cutover/restore rule. A recommendation that ignores those is not a recommendation.

## Tasks

- T1 [x] S2 — Backup-strategy audit: census the live Velero schedules and the two relay PVCs, decide coverage per volume (queue store vs XFTP files), price the loss in re-onboarding, and write the restore-drill gate. Output `docs/research/simplex-relay-backup-audit.md`. Done — 50b88ab05. Route: delegated.
- T2 [x] S1 — Public-exposure risk audit: what internet TLS buys, what it costs (attack surface, metadata custody for friends, legal exposure, ADR-153 conflict, shared queue password as the only auth), and the tailnet comparison with the ACL shape. Output `docs/research/simplex-relay-public-exposure-risk.md`. Done — c05366cf8. Route: delegated.
- T3 [x] S1 — ADR: friend onboarding stays tailnet-only; public exposure rejected with the conditions that would reopen it. Cites T2. Done — 4f5df1afb. Route: inline.
- T4 [x] S3 — Transcript and distillation: reproducible transcription pipeline, the source's LINDDUN methodology and ranking table, then the per-threat grading of this homelab's pipeline with the out-of-scope declarations. Output `docs/research/2026-11-27-messaging-privacy-ssot-hated-one.md`. Done — c7bcd9cad. Route: inline.
- T5 [x] S3 — Apply T4 to the pipeline as a whole: one state map of the deployed messaging infrastructure (transport, push, network, identity, bridge) with the gaps the source exposes. Done — 37c1cbcf0. Route: inline.
- T6 [x] S1,S2,S3 — Checks: `check-adr.sh`, `check-doc-links.sh`, `check-odd-plan.sh`, base integrity; GPG-signed commits, one slice per document. Done — checks below (L6). Route: inline.
- T7 [ ] S1 — Route the credential defect the T2 audit measured: the `smp` start banner, which carries the queue password, is shipped by the filelog collector into VictoriaLogs under the store's retention. The fix is NOT in this lane (S5). It needs its own task in a manifest lane: keep the line out of the log path (drop or redact at the collector) and measure the retention of the `simplex` stream. Blocks any reconsideration of ADR-157 §5. Route: pending.

## Log

- L1 (user, verbatim, 2026-11-27): "ok, ADR de punta a punta no? tailent only + docs .md de audit de
  riesgos y demanda de exponer el servicio publicamente.
  2: simplex-chat necestia backup? hace el 'backup strategy analysis audit' completo y thorough.
  y crea la docs .md
  3: https://www.youtube.com/watch?v=fkjY1usppkM
  tira 'transcription pipeline' de este video.
  Es ORO para toda la 'messagery pipeline' y 'messaging apps', es de las mejores SSOT "the hated one"
  youtube.
  y usalo para el analisis de todo el messagery pipeline infrastructure."
- L2 (prior decisions this plan must respect, 2026-11-26/27): ADR-153 decided the relay pair is
  tailnet-only with a static VIP per relay and a dedicated per-service CA whose private key lives in
  the OpenBao host plane. ADR-156 decided the clipboard/file bridge is KDE Connect on the host and
  that messaging stays on the relay, outside the clipboard path. The relay is identity-anchored (a
  domain, a host, billing behind it) and therefore **outside** the anonymity harness by construction
  (`~/sysadmin/docs/conventions/anonymity-threat-model.md`, "Scope boundary"), governed instead by
  ADR-003/013 and the host credential standard. Any anonymity claim about this relay is a category
  error and must not be made.
- L3 (measured state at plan creation, 2026-11-27): `smp` and `xftp` each 1 replica, 0 restarts;
  Service `smp` is `Recreate`, so every restart is a real dark window on VIP 192.168.100.246 (443 and
  5223 both target 5223). Queue count on the relay went 0 → 4 when the operator's clients were
  configured; `smp-server-store.log` was last written 2026-11-27T20:11:45Z. No `simplex` mention
  found in the Velero schedules searched
  (`infrastructure/controllers/extended/storage/velero/base/schedules/`), which is exactly what T1
  must confirm or refute with the full schedule list.
- L5 (findings this lane produced, 2026-11-27):
  - **No backup coverage at all.** Four PVCs, zero schedules, zero Longhorn jobs in their group, zero
    snapshots. Highest severity is not the gap but the asymmetry: `xftp-config` holds the pinned identity on a
    `Delete`-reclaim distributed volume with no keep policy, so a single prune re-onboards every client.
  - **The queue password reaches the log store.** The `smp` start banner contains the full address; the
    filelog collector ships it to VictoriaLogs with the store's retention, contradicting ADR-153. Routed as T7.
    This also explains a credential that appeared in a parent-session transcript earlier the same day: same line.
  - **Public exposure is not a Service edit.** The access path is CGNAT, so publication requires a second public
    host whose 443 is already the tailnet control plane's.
  - **`xftp` volumes are on `longhorn-distributed`, not `longhorn-strict-local`** as the plan assumed — measured,
    and it is the reclaim-policy asymmetry above that makes it matter.
- L6 (checks, 2026-11-27): `check-adr.sh` PASS (6/6 over 154 files, 152 INDEX rows). `check-doc-links.sh` — the
  slice adds zero findings; the 10 NEW reported are pre-existing drift in files this branch never touched
  (`gga-guardian.md`, `ocr-ui-visual-feedback.md`, `ernie-*.md`, `gods-eye-*.md`), and `check-doc-links` matches
  paths rather than intent, so a two-part citation had to be rewritten to full repo-relative paths before it went
  green. `check-odd-plan.sh` PASS for this plan. `check-base-integrity.sh --base forgejo/main --all` PASS.
- L7 (handoff envelopes, 2026-11-27): T1 → `odd/simplex-relay-hardening/handoff/t1-backup-audit.md`; T2 → `odd/simplex-relay-hardening/handoff/t2-exposure-risk.md`; T3 → `odd/simplex-relay-hardening/handoff/t3-adr.md`; T4 → `odd/simplex-relay-hardening/handoff/t4-transcript.md`; T5 → `odd/simplex-relay-hardening/handoff/t5-pipeline-map.md`; T6 → `odd/simplex-relay-hardening/handoff/t6-checks.md`.
- L4 (transcription method, 2026-11-27): `fetch_content` on the YouTube URL fails without a Google
  session or `GEMINI_API_KEY`. The working pipeline is `yt-dlp` with an explicit player client,
  because the default client hits the `n challenge`:
  `yt-dlp --skip-download --write-auto-subs --sub-langs "en.*" --sub-format vtt --extractor-args "youtube:player_client=android,web_safari,tv" -o <name> <url>`,
  then strip VTT headers, timestamps and the duplicated rolling caption lines. 27.7 KiB of VTT
  reduces to 2,743 words of usable text. A second language request returned HTTP 429, so the pipeline
  fetches one language per run.
- L8 (slice boundary and delivery shape, 2026-11-27): the lane is ~2,100 authored lines across five
commits, past the ~400-line review slice. Delivery stays `single-pr` as declared in the header, because the
artefacts are four documents that only make sense read together and none of them changes a manifest; the slice
boundaries are named here so a reviewer can read one file at a time:
`50b88ab05` backup audit · `c05366cf8` exposure audit · `c7bcd9cad` privacy analysis · `37c1cbcf0` pipeline map ·
`4f5df1afb` ADR-157 + both INDEX files.
