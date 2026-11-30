# Research Index — `athanor` homelab

Snapshot `2026-11-21`. Statuses mirror each file's own header; source of truth
is the file itself, not this table. Rule: one row per doc, newest first within
each section; incident chains stay together in timeline order with the verdict
on one line. Engram mirror topic is noted where one exists (recovery path:
`mem_context` → `mem_search` by topic → `mem_get_observation`).

## Standing references

| Doc | About |
| --- | ----- |
| [cloud-provider-protocol-matrix](cloud-provider-protocol-matrix.md) | 2026-11-27 · Protocol × guarantee matrix for `rclone` remotes, read documentation-only (no credential, no byte moved): which backends actually supply T7's rung-1 hash (S3/B2/pCloud/Dropbox yes; **MEGA and Internxt size-only**; Koofr self-contradictory; SFTP conditional on the remote's `md5sum`, which Storage Box :23 whitelists), what can lock (B2 has Object Lock but rclone exposes none; **R2 has none in its S3 API**), and which can mint write-without-delete (only S3 IAM and B2's `b2_create_key` — every other candidate is a full-account credential). Plus why a `crypt` leg has one rung instead of two (`cryptcheck` refused) |
| [2026-11-26-probe-blindness-fallout-fixes](2026-11-26-probe-blindness-fallout-fixes.md) | Fixes catalogue for the blindness program (#1014: 45→3 blind probes) plus its EXTRA fallout (#1018: hubble-relay boot restarts, eso-webhook 673-loop from a 2160h cert lookahead, manager-`app` proven benign). Issue → fix → PR → proof per row, protected objects, explicit non-changes (AGENTS/skills/postmortem negatives), gaps closed. Sibling: the logs-pipeline catalogue below |
| [2026-11-26-observability-logs-pipeline-fixes](2026-11-26-observability-logs-pipeline-fixes.md) | Fixes catalogue for the three stacked defects that kept the log pillar empty: the exporter host did not exist, then its path was doubled by `otlphttp`, then the collector could not traverse the host log tree as uid 65532. Defect → PR → proof per row, plus the probe defects found in the same lane (45 of 54 blind), the protected objects and the explicit non-changes |
| [offsite-destination-roi](offsite-destination-roi.md) | Reference for the missing offsite leg: how a free tier actually works (rate not quota; only R2 and B2 are 10 GB forever — Infomaniak has none, IDrive's is killed by a 1 TB floor, Storj has no object lock), the full price curve from 7.6 GiB to 16 TB (100 GB = **$7.51/yr on B2**), where each provider stops being the answer, the three properties cloud has that local storage cannot reproduce (separated failure domain, separated administrative authority, availability during your own outage), the 16 TB NAS TCO and why it is **dominated** by Hetzner BX41 |
| [storage-recoverability-taxonomy](storage-recoverability-taxonomy.md) | The five data categories the backup layer decides on (canonical / reconstructible / cache / substrate / orphan), the closed mechanism set, the four-question procedure, and what is normative (NIST RPO/RTO, ISO A.8.13/A.8.14, AWS REL09-BP01) versus folklore (3-2-1 is Krogh 2005; "Gartner tiers" do not exist — the numbered tiers are SHARE/IBM 1992) |
| [crd-knowledge-homes](crd-knowledge-homes.md) | Where CRD knowledge actually lives: generated `schemas/**` (gate, 42 files), per-skill `assets/` snippets, prose contracts in `kinds/`; the pre-agent snippet-directory idea reviewed and rejected with four measured defects (892-line deprecated dump still present, tracked machine-local `.yamlls.json`, three drifted `.fields.txt` copies, two of sixteen groups documented) |
| [kopia-engine-architecture](kopia-engine-architecture.md) | Kopia's four storage layers, client-side key envelope, CLI vs repository-server modes, how Velero composes it (embedded fork 0.16), the Velero-vs-Kopia hierarchy answer, the Longhorn-vs-Kopia snapshot vocabulary trap, the version-skew constraint |
| [backup-plane-extension-roi](backup-plane-extension-roi.md) | ROI of kopiur (Rust operator, alpha v1alpha1, its own maintenance lease) and of a Kopia UI (server-served, delete-by-default, version-skewed) against this cluster; home-operations credibility = process, not durability; verdicts + flip conditions |
| [x402-ows-integration](x402-ows-integration.md) | Facilitator vs outbound payer architecture, Base Sepolia testnet first, and the OWS signing boundary |
| [agentic-contador-harness-reconciliation](agentic-contador-harness-reconciliation.md) | Engram/PKM/homelab/sysadmin reconciliation: self-service accountant goal, what exists, and the licensed-act boundary |
| [cilium-issues-index](cilium-issues-index.md) | Every Cilium issue touched: live FQDN state, open upstream with local verdicts, ruled-out one-liners, decoders |
| [rss-domain-taxonomy](rss-domain-taxonomy.md) | RSS domain taxonomy, source lanes, YouTube caveats and config-as-code feed reconcile model |
| [simplex-relay-workload-analysis](simplex-relay-workload-analysis.md) | Measured footprint of the SimpleX relay pair (`smp-server` + `xftp-server` v7.1.0): ~58 MB RSS and ~0 idle CPU for both, the sizing that fits the node's 240m request headroom, storage classes, the once-ever init ceremony, and three measured configuration traps (`--disable-web`, the 443 binds under non-root, the password embedded in the server address) |

## Incident chain: ROMM restore drill and platform cascade (2026-11-23)

Read in timeline order. Verdict: a single-node cordon broke CoreDNS/CSI, a Cilium identity mismatch blocked Longhorn's S3 upload, and Longhorn scheduled-space plus a `WaitForFirstConsumer` script bug blocked restore. All repaired; final drill PASS metadata-only.

| Date | Doc | One line |
| ---- | --- | -------- |
| 2026-11-26 | [postmortem-2026-11-26-cordon-csi-outage](postmortem-2026-11-26-cordon-csi-outage.md) | **Twice corrected, now settled**: the node came up cordoned (safeoff `--drain`), nothing scheduled, CoreDNS sat `Pending` 30 min, DNS had no answer, Longhorn CSI went fatal and every PVC mount failed. Control case: the 11-24 boot without a cordon was fine. Fixed by the cordon change; node-local DNS explicitly withdrawn as a recommendation. |
| 2026-11-23 | [postmortem-2026-11-23-romm-restore-drill](postmortem-2026-11-23-romm-restore-drill.md) | Cordon → CoreDNS/CSI outage → Cilium S3 ingress denial → Longhorn scheduled-space and drill sequencing blockers; protected snapshots and PVCs untouched. |
| 2026-11-23 | [2026-11-23-platform-and-gitops-fixes](2026-11-23-platform-and-gitops-fixes.md) | Issue → fix → PR → proof map for PRs 820/821/822/827/829/831/834/839, protected objects and remaining blockers. |
| 2026-11-23 | [harness-analysis-2026-11-23](harness-analysis-2026-11-23.md) | ODD continuity worked; verifier admission, helper probes, CI status, credential ceremonies and delivery size need sharper declarations. |
| 2026-11-24 | [harness-extension-and-agentic-skills](harness-extension-and-agentic-skills.md) | Boundary map: harness owns routing/ODD/verification/memory; repo skills own domain HOW and gates; two skill trees and disk-only registry are the main drift risk. |

## Incident chain: post-reboot webhook-deadlock outage (2026-11-30)

Read in timeline order. Verdict: uncordon was not the cause — longhorn-manager deadlocked on its own admission-webhook preflight after a DNS flap, taking CSI and every Longhorn mount down with it; deleting the manager pod self-healed the plane in ~4 min, ghost pods were deleted (not uncordoned) back to life, and three red herrings (slow ghcr pull, red ESO, personal-site 401) got three different verdicts. No PVC touched, no data lost; openbao self-healed via transit auto-unseal.

| Date | Doc | One line |
| ---- | --- | -------- |
| 2026-11-30 | [postmortem-2026-11-30-reboot-csi-forgejo-outage](postmortem-2026-11-30-reboot-csi-forgejo-outage.md) | **Start here**: timeline, 7-hypothesis ladder, live fix (manager delete + ghost deletes + ESO force-sync), observability gap, declared unknowns |
| 2026-11-30 | [TIL webhook-deadlock](../til/2026-11-30-longhorn-webhook-deadlock.md) | One-idea version: the manager IS the webhook — delete the pod, never the webhook objects; preflight self-heals in ≤2m |
| 2026-11-30 | [TIL completed-maxpods](../til/2026-11-30-completed-pods-maxpods.md) | One-idea version: `Unknown` + 0 restarts + 20h = ghost (delete); `Too many pods` with corpses = prune `Succeeded` cluster-wide first |
| 2026-11-30 | [2026-11-30-herdr-resurrect-native-session](2026-11-30-herdr-resurrect-native-session.md) | Parallel same-day track: why the native agent_session never arrives (resume_not_accepted ordering, silent-ok, snapshot never surfaces it) and what actually restores hashes (argv/store) |

## Incident chain: Longhorn silent backup gap (2026-10-28 → 2026-11-18)

Read in timeline order. Verdict: per-app labels never enrolled (PVC label does not propagate) + `default` group with no jobs = scheduled silence; fix in 5 layers (ADR-131 lifecycle classes, 4 class jobs, 18 live labels, ordered shutdown, per-volume observability), proven by a disposable chaos loop with zero leftovers. First 03:10 firing post-merge pending.

| Date | Doc | One line |
| ---- | --- | -------- |
| 2026-11-18 | [postmortem-2026-11-18-longhorn-plane](postmortem-2026-11-18-longhorn-plane.md) | **Start here**: timeline, ruled-out hypotheses, 5-layer fix, open threads |
| 2026-11-18 | [TIL firing-not-label](../til/2026-11-18-longhorn-firing-not-label.md) | One-idea version: the label does not protect, the firing does; job before label |
| 2026-11-18 | [TIL retain-no-autogc](../til/2026-11-18-longhorn-retain-no-autogc.md) | One-idea version: Retain never GCs; manual teardown order + `--wait=false` |

## Incident chain: gateway Envoy→pod stall (2026-11-02 → 2026-11-04)

Read in timeline order. Verdict: BPF host routing drops the TPROXY reply;
fix H1 `bpf.hostLegacyRouting: true` (PR #290). Engram topic:
`gateway-envoy-2026-11`.

| Date | Doc | One line |
| ---- | --- | -------- |
| 2026-11-02 | [TIL cilium-l7-proxy-outage](../til/2026-11-02-cilium-l7-proxy-outage.md) | Sibling CNP-leg view: L7 proxy stalls, L4 passes; live-patch proof |
| 2026-11-03 | [cilium-envoy-human-guide](cilium-envoy-human-guide.md) | Mechanism deep-dive + recall drills (14 concepts, open threads) |
| 2026-11-04 | [gateway-envoy-postmortem](gateway-envoy-postmortem.md) | **Start here**: timeline, 10-hypothesis ladder, fix, lessons |
| 2026-11-04 | [TIL gateway-envoy-bpf-host-routing](../til/2026-11-04-gateway-envoy-bpf-host-routing.md) | One-idea version: identical xDS diff ⇒ reply-path; knob + precedents |

Live trackers (ephemeral, retire with the worktrees): `odd/tasks/gateway-envoy-repair.md`
(Lane A, L1–L30), `odd/tasks/cilium-update.md` (Lane B 1.20.4, L1–L11).
Upstream: `cilium/cilium#49784` (ours, open), `#35559`/`#30510`/`#32592`
(same-signature precedents).

## Incident chain: morning DNS blackout + HAProxy CrashLoop (2026-11-28)

Read in timeline order. Verdict: a ~10 min cluster DNS blackout (single-replica CoreDNS recreated 08:58) crashed every workload that dies at boot without its dependency — HAProxy worst (fatal DNS at startup, 33 restarts). Fixed at the victim level (resolvers + init-addr, PR #1099); the systemic fragility (1 replica, no boot retry) is proposed, not changed. Engram topic: `haproxy-dns-crashloop-2026-11-28`.

| Date | Doc | One line |
| ---- | --- | -------- |
| 2026-11-28 | [postmortem-2026-11-28-haproxy-dns-crashloop](postmortem-2026-11-28-haproxy-dns-crashloop.md) | **Start here**: timeline, 4-hypothesis ladder, fix, cluster-wide restart sweep, observability gap, declared unknowns |
| 2026-11-28 | [TIL haproxy-dns-startup](../til/2026-11-28-haproxy-dns-startup.md) | One-idea version: every HAProxy `server` hostname needs `resolvers` + `init-addr last,libc,none`; `nameserver` takes a literal IP only |

## Incident chain: platform storage + OpenBao outage (2026-11-28 → 2026-11-29)

Read in timeline order. Verdict: Longhorn CSI missing + OpenBao restarts took Postgres down ~15h (last up 28th 22:10 UTC, ready 29th 13:18Z); museum panicked one minute before DB recovery and ESO stayed `SecretSyncedError` until a manual `force-sync` + pod delete. Fixed live, no git change. Engram topic: `ente-platform-outage-2026-11-29`.

| Date | Doc | One line |
| ---- | --- | -------- |
| 2026-11-29 | [postmortem-2026-11-29-ente-platform-outage](postmortem-2026-11-29-ente-platform-outage.md) | **Start here**: timeline, 5-hypothesis ladder, live fix (force-sync + pod delete), observability gap, declared unknowns |
| 2026-11-29 | [TIL ente-recovery-order](../til/2026-11-29-ente-recovery-order.md) | One-idea version: DB healthy → store Ready → force-sync ES → delete museum pod; deleting earlier is a wasted retry |

## Incident chain: pod→proxy L7 hand-off (2026-11-13 → 2026-11-15)

| Doc | About |
| --- | ------ |
| `postmortem-2026-11-16-forgejo-oidc-rollout.md` | Tres caídas completas del forge (#430, #442, 2026-11-15) por poner el fetch OIDC en un init con `strategy: Recreate`; por qué la VIP, el HTTP in-cluster y el ClusterIP solo fallaron cada uno en distinto punto; el endpoint TLS in-cluster con ClusterIP pinneada; los cuatro chequeos previos y la receta de revert
| `postmortem-2026-11-15-datapath-handoff.md` | Dos caídas de DNS cluster-wide y una del ingress causadas por enganchar proxies cuyo hand-off pod→L7 está roto; los tres valores de Cilium que no eran el fix; el lazo DNS→Flux→artefacto viejo; espacio de soluciones S1-S5 |
| `cilium-issues-index.md` | Sección `Pending (NOT FILED)` actualizada: mecanismo medido (`transparent=null` + TPROXY contando), contrapruebas y los cuatro valores retirados |
| `cilium-gateway-l7-upstream-issue.draft.md` | Draft parkeado (Cilium no procesa issues de IA); update 2026-11-15 con el mecanismo y la nota de alcance DNS |
| `cilium-fqdn-egress-parked.md` | (2026-11-25) Parked con evidencia: G1/G2/G3 mergeados, hand-off probado hasta CoreDNS, reply fantasma; por qué el lab BPF se aparca (riesgos/límites), mapa de qué sigue roto vs qué funciona, y el diseño del forward-proxy (gost pilot en ddns-updater) como salida sin tocar Cilium |

## Incident chain: Komga double volume-entry stall (2026-11-17)

| Doc | About |
| --- | ----- |
| [postmortem-2026-11-17-komga-pod-stall](postmortem-2026-11-17-komga-pod-stall.md) | **Start here**: pod 1h en `ContainerCreating` sin IP; k3s.log nombra `failed to process volumes=[comics]`; throwaways A/B/C prueban shape→fix; rev 2 race + `suspend/resume`. Fix PR #602. Engram topic: `komga-pod-stall-2026-11-17` |
| [TIL komga-double-volume-entry](../til/2026-11-17-komga-double-volume-entry.md) | One-idea version: dos entries del mismo PVC cuelgan el kubelet; una entry + N mounts arranca |

## Other research

| Doc | About |
| --- | ----- |
| [2026-11-27-messaging-privacy-ssot-hated-one](2026-11-27-messaging-privacy-ssot-hated-one.md) | 2026-11-27 · The Hated One / LINDDUN ranking of every messaging app, transcribed with a reproducible `yt-dlp` pipeline, then applied to this homelab: the relay buys the *linkability-service* property (no provider to compromise) and custody at E0, and it **sells metadata mixing** — one endpoint is worse than SimpleX's public network against an observer. Out of scope by construction: identity-anchored, so no anonymity claim in either direction |
| [simplex-relay-public-exposure-risk](simplex-relay-public-exposure-risk.md) | 2026-11-27 · Risk audit for exposing the relay publicly: CGNAT forces a second public host whose 443 is headscale's, one shared queue password with no per-friend revocation, operator becomes metadata custodian, credential-in-logs defect on the same path; tailnet ACL alternative with real command shapes and eight reversal conditions |
| [simplex-relay-backup-audit](simplex-relay-backup-audit.md) | 2026-11-27 · Backup-strategy audit of the `simplex` namespace. Verdict: **none of the four relay PVCs is covered by any lane** — no Velero schedule, no Longhorn job in the volume's group, zero snapshots, offsite RPO undefined. Highest severity: `xftp-config` holds the pinned identity on a `Delete`-reclaim volume, one prune from unrecoverable re-onboarding |
| [gods-eye-view-tiles-anonymity-audit](gods-eye-view-tiles-anonymity-audit.md) | 2026-11-28 · God's Eye View vs tiles.athanor.local: veredicto no-anónimo por arquitectura, tabla R1-R7, metadata aunque sea keyless, y decisión de mantener tiles sin integrar GEV |
| [ente-deployment-decisions](ente-deployment-decisions.md) | 2026-11-24 · Chart-vehicle trade-off matrix + every remaining Ente deployment point with evidence, owner, gate and PROVISIONAL/UNDECIDED status; app-template selected in ADR-149 |
| [rabby-vendored-context](rabby-vendored-context.md) | 2026-11-24 · Curated Rabby/Ravi context: phone custody, copy/QR and receiver semantics, Base IDs, OWS wallet-name boundary, source pointers and explicit unknowns |
| [manga-metadata-enrichment](manga-metadata-enrichment.md) | 2026-11-24 · Veredicto: tracking e identidad no necesitan texto de capítulo; MangaDex como candidato P0, orden de adaptadores [!], esquema P0/P1 propuesto y fases sin escritura en Komga ni P3/P4 |
| [al-vuelo-capture](../conventions/al-vuelo-capture.md) | 2026-11-24 · Locator + voz→PKM: contrato con sha256, adapter Komga read-only por env, fallback a la pipeline de transcripción existente; cómic/manga = página + idea hablada, sin OCR/visión, sin fork ni canal inverso; guía y plan de tests en `odd/al-vuelo-capture-bridge/` |
| [librarr-integration](librarr-integration.md) | 2026-11-24 · Books acquisition writer on the shared media claim: Prowlarr-only Torznab/Newznab registry via `LIBRARR_SOURCES_PATH`, no direct-source drivers or CSV import, ADR-133 writer/reader split, qBit hardlink contract and internal-only route |
| [spoken-source-curation-retrieval](spoken-source-curation-retrieval.md) | 2026-11-23 · ASR transcript is derived source material, not private raw: source snapshots under `anexos/fuentes-audio/`, snippets → atomic notes → lookup; Qdrant/Engram plugin NO-GO and audiobook full-text implications |
| [tor-http-connect-sidecar](tor-http-connect-sidecar.md) | 2026-11-22 · Design-only Tor daemon + gost HTTP CONNECT sidecar for a future Miniflux: anonymity from Tor `SocksPort` 9050, remote DNS, fail-closed/E1 leak gates, not a cluster-wide proxy |
| Curated denied-source + egress decision (external) | 2026-11-22 · See XREF-001 in docs/research/external-research-index.md — docs-only verdict, ADR still Proposed, no purchase or credential; curated detail lives in the private lane |
| [gost-egress-scope-decision](gost-egress-scope-decision.md) | 2026-11-22 · Decisión de alcance del HTTP proxy: intent original arr/media-only, por qué cluster-wide es pensable pero no autorizado, veredicto media-only, triggers, contrato estable y corrección v2→v3 |
| [proxy-engine-map](proxy-engine-map.md) | 2026-11-22 · SSOT terminológica de proxies: dirección/capa por engine (gost v2, go-gost v3, tinyproxy, privoxy, HAProxy, Envoy, frp, rathole, Tor), consecuencia en CNP, sucesión v2→v3 y backlog derivado |
| Curated ebook-backend evaluation (external) | 2026-11-22 · See XREF-002 in docs/research/external-research-index.md — downloader/manager bridge verdict, unvalidated PDF path, **no integration**; curated detail lives in the private lane |
| [miniflux-rss-retention](miniflux-rss-retention.md) | 2026-11-22 · Veredicto: con defaults no hay noticias acumuladas durante años (archivado 60/180 d); sin wipe semanal/mensual — destructivo sin Barman/off-site — y medir crecimiento antes de decidir |
| [homelab-functional-necessities-rationale](homelab-functional-necessities-rationale.md) | 2026-11-21 · SSOT del porqué: gaps funcionales/profesionales lifespan oriented; cada respuesta ligada a evidencia, no inventario |
| [rss-reader-selection](rss-reader-selection.md) | 2026-11-21 · RSS/Atom como protocolo pull + veredicto Miniflux vs FreshRSS/CommaFeed: filtrado, privacidad, seguridad y K8s fit |
| [rss-alternatives](rss-alternatives.md) | 2026-11-24 · Mobile/Headscale access, Capy Reader, FreshRSS y RSSGuard: Miniflux sigue siendo el servidor correcto; el gap real es DNS/TLS del teléfono, no el agregador |
| [comics-manga-acquisition-lane](comics-manga-acquisition-lane.md) | 2026-11-20 · Planeamiento docs-only de la pipeline de adquisición cómics/manga: ejemplos verbatim del operador con `la broma inmortal Shoker` ambigua (G0), veredictos de Prowlarr/qBit-gluetun/Mylar3/Suwayomi/komf/comictagger/Komga, taxonomía `comics/` vs `manga/` desde la SSOT, compuertas G0–G3 con dueño humano y slices P1–P2 propuestos (sin proveedor, VPN, manifiesto ni cluster) |
| [tankarr-manga-pilot](tankarr-manga-pilot.md) | 2026-11-20 · Piloto semántico de Tankarr `v0.16.0` contra `20th Century Boys`: negative control y fixture de 249 capítulos pasan (2 tests, exit 0); veredicto **semántica PASS / deployment NOT READY** — chart OCI, UID/GID 568, PVCs, auth/secreto y gates provider/VPN siguen bloqueantes |
| [abs-audio-optimization-engine](abs-audio-optimization-engine.md) | 2026-11-20 · Research T1: ¿reinventamos la optimización de audio? El encoder ya existe (`ffmpeg`/`libopus`); `abopus` aporta la política de Opus 24-32k mono y `ffmpeg-skill` la disciplina probe→dry-run→verify, pero ninguno cubre ABX + backup + API de ABS. Veredicto: capa propia delgada, sin dependency nueva; Opus 32k mono candidato con AAC-LC 64k mono como fallback |
| [ci-throughput-decisions](ci-throughput-decisions.md) | 2026-11-19 · Decisión de la ronda: triggers primero (skip-ci/path gate), concurrencia ya cubierta por el default de Forgejo, caché condicional a baseline (servidor interno + PVC → vendor action → gha-cache-server → RustFS/R2), capacity 3 solo con 48 h de métricas |
| [ci-provider-reanalysis](ci-provider-reanalysis.md) | 2026-11-19 · Reanálisis de GitHub Actions / providers externos: costo hosted ≈ USD 0.10/PR no es el bloqueo; lo son checkout vendoreado, secret boundary, registry, gate plumbing y política mirror-only. Forgejo sigue autoritativo; revisar solo con espera de cola medida |
| [emu-config-as-code](emu-config-as-code.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [sdrl-ps1-adapter](sdrl-ps1-adapter.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [sdrl-n64-adapter](sdrl-n64-adapter.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [sdrl-ps2-adapter](sdrl-ps2-adapter.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [sdrl-gc-adapter](sdrl-gc-adapter.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [sdrl-ingest-pipeline](sdrl-ingest-pipeline.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [sdrl-ps3-adapter](sdrl-ps3-adapter.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [sdrl-bytes-source-adapters](sdrl-bytes-source-adapters.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [romarr-odd-gaps](romarr-odd-gaps.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [romarr-evaluation](romarr-evaluation.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [romarr-torrent-sources](romarr-torrent-sources.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [gamarr-evaluation](gamarr-evaluation.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [ps5-emulation-landscape](ps5-emulation-landscape.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [gpu-post-operations](gpu-post-operations.md) | Runbook diferido: baseline pre-GPU, criterios de aceptacion por plataforma, migracion (carve-out, hardware-limits, contencion) |
| [emulator-bios-and-media-prep](emulator-bios-and-media-prep.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [emulator-shader-pipeline-cache](emulator-shader-pipeline-cache.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [videogames-pc-integration](videogames-pc-integration.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [windows-compat-raven-rust](windows-compat-raven-rust.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [joystick-sensors-hall-tmr](joystick-sensors-hall-tmr.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [linux-gaming-wine](linux-gaming-wine.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [videogames-ecosystem-reference](videogames-ecosystem-reference.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [videogames-controllers](videogames-controllers.md) | 2026-11-22 · retired reference; stub retained as a stable link target (ADR-139) |
| [youtube-egress-privacy](youtube-egress-privacy.md) | 2026-11-18 · Egress para ytdl-sub: directo residencial por default, proxy gluetun opt-in, Tor descartado; con trigger de revisión |
| [document-management-alternatives](document-management-alternatives.md) | 2026-11-17 · DMS paperless-like para LIFESPAN: paperless-ngx diferida por cociente, carpeta + toolkit-CLI elegida (ADR-128), piloto liviano de fase-2 con gates G0–G4 · cierre 2026-11-24: veredicto NO integrar Papra ahora (ver §10) |
| [factura-e-study-strategy](factura-e-study-strategy.md) | 2026-11-17 · Orden de estudio Factura E (CUIT → PV E → MiPyME → prueba) y filtro de tutorial: ningún video ni link profundo se afirma sin verificar |
| [post-job-operations](post-job-operations.md) | 2026-11-17 · Checklist del día que se firma la oferta: alta de monotributo, punto de venta E y primer vault; roles en git, valores fuera |
| [homelab-dashboard](homelab-dashboard.md) | Homepage Fase 1, arr-dashboard DEFER con trigger; SparkBox descartado (appliance, no chart) |
| [matrix-selfhost-audit](matrix-selfhost-audit.md) | Matrix selfhost pre-deploy audit: k8s vs host, Synapse vs Dendrite vs Conduit-family — verdict Synapse monolith + CNPG, docs-only |
| [honor-x6a-plus-edge](honor-x6a-plus-edge.md) | Honor X6A Plus measured baseline (whitelist-only): WDY-LX3/Android 14/arm64/mt6765, udev+USB outcome, DroidDesk Zink mapping, S10, docs-only |
| [droiddesk-edge](droiddesk-edge.md) | DroidDesk (Linux-on-Android, inverse of Waydroid) encuadrado contra el plan ZeroClaw móvil: S8 edge-executor headless + S9 cero secretos en el teléfono, docs-only |
| [postmortem-2026-11-14-contingent-dns-grant](postmortem-2026-11-14-contingent-dns-grant.md) | DNS granted by identity only worked while the node translated the ClusterIP pre-policy; address lanes shipped (`c5df5f20`), no outage |
| [postmortem-2026-11-18-gh-cli-popups](postmortem-2026-11-18-gh-cli-popups.md) | 2026-11-18 · Cada `gh` pedía Allow con el hijo 6h live: el harness estaba bien, los ejemplos lo esquivaban (`secret-tool` inline = un Allow por comando); fix doctrinal T1–T3 + proof live cero diálogos. Engram topic: `gh-cli-popups-2026-11-18` |
| [postmortem-2026-11-22-gh-popup-recurrence](postmortem-2026-11-22-gh-popup-recurrence.md) | **Doc Steel** · Por qué el pop-up sobrevivió a cuatro fixes: el merge llegó al repo pero no al lector (96/161 worktrees sin S12, 5 skills globales con `gh` bare, sin fallo cerrado); suite de superficie, guard exit 97 y doctor de lanes. Engram topic: `gh-popup/root-cause` |
| [soulseek-ui](soulseek-ui.md) | ¿Nicotine+ es la mejor UI de Soulseek? Verdict: Nicotine+ desktop, slskd server/web |
| [bitmagnet](bitmagnet.md) | Bitmagnet as Prowlarr indexer — verdict DEFER, with trigger |
| [floci-vs-opencloud](floci-vs-opencloud.md) | floci vs OpenCloud for a selfhosted cloud in the homelab |
| [alchemy-topology](alchemy-topology.md) | — |
| [data-eng-narrative](data-eng-narrative.md) | — |
| [linkedin-alternatives-roi-geo](linkedin-alternatives-roi-geo.md) | — |
| [mutt-wizard-analysis](mutt-wizard-analysis.md) | — |
| [ernie-5.5-flash-preview-worker-analysis](ernie-5.5-flash-preview-worker-analysis.md) | ERNIE 5.5 Flash as an ODD worker: agentic-strong, general-knowledge-weak; reasoning starves the answer at low `max_tokens`; blocked on the Baidu ZDR precedent |
| [openrouter-non-chat-models](openrouter-non-chat-models.md) | Image/TTS/video models cannot enter `/model` — separate pi model class, codemode-only; what OpenRouter serves and what it costs |
| [observability-demand-audit](observability-demand-audit.md) | — |
| [observability-logs-traces-rationale](observability-logs-traces-rationale.md) | — |
| [pimalaya-delta-analysis](pimalaya-delta-analysis.md) | — |
| [portfolio-gap-t1-5](portfolio-gap-t1-5.md) | — |
| [professional-infra-curated-context](professional-infra-curated-context.md) | — |
| [pulumi-agent-notes](pulumi-agent-notes.md) | — |
| [sso-engines-dev-prod-2026-11](sso-engines-dev-prod-2026-11.md) | Kanidm vs Authelia vs Authentik vs Keycloak: DeepSeek claim check + dev/prod usage; verdict keep feat/sso-authelia |
| [oidc-implementation-analysis-authelia](oidc-implementation-analysis-authelia.md) | OIDC deferral + Jellyfin/Roku edge exclusion: single-user household decisions (D1–D4) |
| [zola-evaluation](zola-evaluation.md) | — |
