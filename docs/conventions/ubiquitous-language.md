# Ubiquitous Language — Homelab Glossary (SSOT)

This document is the **single source of truth for project-specific terminology** — a local, versioned reference that fixes canonical terms for agents and the dev team (S1).

Terms live here only. The `homelab-vocabulary` skill and `AGENTS.md` reference this file; they never duplicate definitions.

## Entry schema (Pocock)

Each entry uses: **Term / Status / Definition / Avoid / Relations / Flagged ambiguity**.

- **Status:** `confirmed` (canonical), `proposed` (candidate awaiting confirmation), `rejected` (forbidden, kept on record with reason + date).

## Terms

### image-pipeline — confirmed

- **Definition:** build (buildah/podman) → tagging → push to Forgejo Container Registry; produces OCI artifacts.
- **Avoid:** "container-pipeline", "image-build", "pipeline" (unqualified).
- **Relations:** `image-pipeline` → `oci-artifacts` → `forgejo-registry`; distinct from `ci-pipeline` (tests/validation) and `flux-reconciliation` (GitOps deploy).
- **Flagged ambiguity:** pipeline alone is ambiguous; always qualify.

### oci-artifacts — confirmed

- **Definition:** OCI artifacts produced by the image-pipeline, tagged short-SHA + `latest` with digests pinned as the consumed identity.
- **Avoid:** unqualified "images" when the digest identity is meant.
- **Relations:** produced by `image-pipeline`; stored in `forgejo-registry`; consumed via digest by `flux-reconciliation`.
- **Flagged ambiguity:** none.

### forgejo-registry — confirmed

- **Definition:** The canonical Forgejo Container Registry at `registry.athanor.local`, the sole push/pull home for homelab OCI artifacts.
- **Avoid:** `forgejo.athanor.local` as a registry hostname.
- **Relations:** stores `oci-artifacts` built by `image-pipeline`.
- **Flagged ambiguity:** none.

### ci-pipeline — confirmed

- **Definition:** Tests and validation (L1–L4) that verify changes without building or publishing OCI artifacts.
- **Avoid:** "image-pipeline", "build pipeline" for validation-only runs.
- **Relations:** distinct from `image-pipeline` (build/push) and `flux-reconciliation` (GitOps deploy); runs before publish; runs `validation` (L1–L4), never `testing`.
- **Flagged ambiguity:** "pipeline" alone always qualified — use `ci-pipeline` for validation, `image-pipeline` for build/push.

### flux-reconciliation — proposed

- **Definition:** GitOps deploy path in which Flux consumes pinned OCI digests and reconciles cluster state.
- **Avoid:** "deploy pipeline", "CD pipeline" as synonyms.
- **Relations:** consumes digests from `oci-artifacts`; distinct from `image-pipeline` and `ci-pipeline`; `testing` proves behavior after this path reconciles, `validation` proves manifests before it.
- **Flagged ambiguity:** none.

### gate — proposed (2026-11-05)

- **Definition:** A check that must pass before progress; red blocks the change (merge, reconcile, or lane advance).
- **Avoid:** "signal", "watcher verdict", "planned" for a blocking check; "gate" for a report-only check.
- **Relations:** enforced inside `ci-pipeline` and disposable lanes (e.g. `validate-cnp` GATE in the disposable-full lane); opposite of `signal`; a `planned` row becomes a `gate` or `signal` only after producing a real verdict on a real reconcile.
- **Flagged ambiguity:** bare "check" never means gate — always qualify `gate` vs `signal`.

### signal — proposed (2026-11-05)

- **Definition:** A report-only check; red is information, never a block.
- **Avoid:** "gate" for an advisory check; "pass" for a signal that stayed silent by design.
- **Relations:** opposite of `gate`; e.g. kube-linter report-only pilot, L1 yamllint signals; watchers are signals taken to their limit (poll external state, alert on transition, never mutate).
- **Flagged ambiguity:** a green week of silence is the feature (quiet on steady state), not missing evidence — see `continuous` watchers.

### planned — proposed (2026-11-05)

- **Definition:** Agreed and specified, not yet implemented; a row that has never produced a real verdict on a real reconcile.
- **Avoid:** "signal" or "gate" for a row with no verdict yet; silently dropping a row that cannot run reliably instead of keeping it `planned`.
- **Relations:** graduates to `signal` or `gate` only on a real verdict; e.g. L6 observability rows and the server-side diff row stay `planned` until they judge a real reconcile.
- **Flagged ambiguity:** none.

### validation — proposed (2026-11-05)

- **Definition:** Proving manifests correct *before* Flux reconciles (well-formed, renderable, schema-valid); runs on the workstation, no cluster.
- **Avoid:** "testing" for pre-reconcile proof; "validation" for post-reconcile behavior.
- **Relations:** what `ci-pipeline` runs (L1–L4); opposite of `testing`; answers "is this YAML well-formed, renderable, schema-valid?" while `testing` answers "does it work?".
- **Flagged ambiguity:** green `validation` never implies behavior — qualify the runtime (workstation vs cluster).

### testing — proposed (2026-11-05)

- **Definition:** Proving the cluster behaves *after* Flux reconciles ("does it work?"); runs against a live or disposable cluster, never as a render check.
- **Avoid:** "validation" for post-reconcile behavior; "monitoring" for a bounded post-reconcile verdict; "security" for the adjacent oracle ("is it safe when it works?").
- **Relations:** follows `validation`; lanes: disposable-k3d, post-reconcile smoke, `continuous` watchers (report-only witnesses for the 2026-11-04 family: `kfree_skb` datapath watch + gateway-legs probes per postmortem §§4–5/7 — pod vantage cannot see L7, hence PR #302 reverted the in-cluster probe); neighbour F1 `hubble-ui` policy-denied (postmortem §9: policy finding, not datapath); Tetragon stays outside the cadence until a §9 trigger fires.
- **Flagged ambiguity:** green smoke never implies the next render is valid; watchers poll, they never gate.

### conformance — proposed (2026-11-14)

- **Definition:** Platform-agnostic baseline testing of the `k8s-envelope` a workload carries — chart vehicle renders, probes fire, CNP admits the declared peers and nothing else, PVC binds, backup lands, ESO payload resolves — proving the envelope behaves identically whether the workload is Navidrome, Jellyfin, Linkding or Lidarr, because it never asserts anything the application does. Upstream sense is kept deliberately: CNCF's Certified Kubernetes Conformance Program (SIG-Architecture conformance tests, `kubernetes/community`; <https://www.cncf.io/training/certification/software-conformance/>) names a fixed, versioned, implementation-independent suite, and the NIST CSRC Glossary (<https://csrc.nist.gov/glossary>, term *conformance*) frames conformance as fulfilment of a specified requirement. Homelab addition is the scope (the envelope), not the concept.
- **Avoid:** `baseline testing` or `baseline contract` alone (name the global the suite holds constant); `generic tests`, `infra tests`, `platform tests`; `smoke` for this class; and `conformance` for workload-specific acceptance — that is `workload-conformance`.
- **Relations:** its checklist is derived from the `workload-decision-review` verdict table, so every workload is judged by one fixed list; tests the `k8s-envelope` and nothing beyond it; runs after `validation`, inside `testing` (the disposable lane); opposite of `workload-conformance`, with zero shared assertions.
- **Flagged ambiguity:** upstream `Kubernetes conformance` is the CNCF-certifiable suite of a Kubernetes *distribution*, not our envelope — in prose qualify as `k8s-envelope conformance` and never imply our suite is the CNCF one. Bare `conformance` is also never the workload verdict: scope decides (envelope vs application) — the envelope is this term, the application is `workload-conformance`.

### workload-conformance — proposed (2026-11-14)

- **Definition:** The workload-specific half of the testing contract: an acceptance plan **generated at runtime** for exactly one workload — fetch the engine's own docs and that engine's testing best practices, then write the plan for that app — never vendored per workload. Built from `conformance`; its verdict uses ISTQB's *acceptance testing*, testing conducted to determine whether a system satisfies acceptance criteria and to enable the user to decide whether to accept it (<https://glossary.istqb.org>, term *acceptance testing*), so ISTQB `acceptance` is the synonym of the **verdict**, not of the suite. Boundary example: Lidarr (indexer search against `torrent-plane`, music import path, *arr API key, hardlink import onto `media-library`) and Authelia (`/api/authz/ext-authz` 200/401 over a `protected-route`, OIDC round-trip, `access_control` policy) share one `conformance` suite and need completely different workload-conformance plans.
- **Avoid:** `per-workload skill`, `vendored test suite`, `app tests` (ambiguous), `smoke` for this class, and `acceptance` naming the whole activity (it names the verdict it produces).
- **Relations:** totally decoupled from `conformance` — no assertion may appear in both; the plan lives in `odd/<feat>/testing-plan.md` (T0 skeleton + post-exec full) per `odd/tasks/testing-harness.md` S5; consumes `fetch-stack` for engine docs; its verdict is the `<workload>`-specific half of the pre-PR testing phase that `conformance` alone cannot give, and it never re-proves the envelope; a lane handler such as the net-probe/netshoot skill may execute one step, but it is never the plan.
- **Flagged ambiguity:** `smoke` never names a behavioral suite of this class — it stays the shallow liveness/storage probe (`tests/storage/longhorn-smoke-test.yaml`), and the `post-reconcile smoke` wording in the `testing` entry covers L6 signals and backup freshness, not acceptance. `testing plan` alone is ambiguous between this generated per-workload plan and the fixed `conformance` checklist; qualify which branch is meant.

### fetch-stack — proposed (2026-11-05)

- **Definition:** the ordered L0→L4 internet-fetch chain (cache, direct primary-source fetch, local crawl4ai, private metasearch, paid APIs last) with fallback and quota-guard rules; the system the `fetch-strategy` skill operates.
- **Avoid:** "search infra" (vague); "SearXNG setup" (one layer, not the stack); "proxy" (implies traffic interception, which the stack never does).
- **Relations:** operated by the `fetch-strategy` skill; runs on `workstation-plane`; L3 engine set in the skill's `references/`; graduates via the fetch-resilience ODD T6 drill.
- **Flagged ambiguity:** bare "search" never means `fetch-stack` — always qualify (the `web_search` tool vs the `fetch-stack` chain).

### workstation-plane — proposed (2026-11-05)

- **Definition:** everything the operator runs on workstation podman (`fetch-stack`, future harnesses); explicitly NOT cluster workloads — no Flux, no Helm, no CNP/storage/secrets domains.
- **Avoid:** bare "local" (ambiguous: local cluster? localhost?); `apps/` (cluster-plane by definition); "self-hosted" as a distinguisher (everything here is self-hosted — the plane is the distinction).
- **Relations:** opposite of cluster-plane (implicit: everything under Flux/GitOps); home of operator tooling; SearXNG/crawl4ai run here via `podman run`/quadlets.
- **Flagged ambiguity:** "deploy to `workstation-plane`" never means a HelmRelease — it means a podman unit; cluster deployment analysis (app-template, CNP, PVC, ESO) never applies here.

### postmortem — proposed (2026-11-04)

- **Definition:** registro estructurado y blameless de un incidente: timeline, causa raíz, lecciones y acciones verificables. Lleva dos campos obligatorios, ganados en el incidente del gateway de 2026-11-04: **gap de observabilidad** (qué no vio la telemetría, y por qué) y **desconocidos declarados** (lo que sigue sin explicación, con la hipótesis más fuerte y el dato que faltaría para probarla).
- **Avoid:** "post-mortem" (con guión), "review", "autopsy".
- **Relations:** child of `incident-closeout`; neighbour `TIL`; non-relation `blameless-retro-sin-artefacto` (a retro without artefact is not a postmortem). Un postmortem sin gap de observabilidad es una narración, no un postmortem: cuenta el pasado sin prevenir el siguiente.
- **Flagged ambiguity:** bare "review" never means postmortem — always qualify; "autopsy" implies blame and is forbidden. "Root cause" nunca se usa para tapar un desconocido: si el disparador no está probado, se declara como desconocido en vez de inferirse.

### k8s-envelope — proposed

- **Definition:** the mandatory wrapper every homelab workload carries: storage + security + observability + networking decisions plus chart vehicle, PriorityClass, probes, and image pin.
- **Avoid:** "envelope" (unqualified), "wrapper", "helm envelope".
- **Relations:** decided by `workload-decision-review`; authored by `design-cilium-policy` / `app-template-workload` / `namespace-contract`.
- **Flagged ambiguity:** never means upstream envelope encryption — always qualify as `k8s-envelope`.

### torrent-plane — proposed (2026-11-10)

- **Definition:** L1 of the arr-stack: gluetun (kill-switch VPN) + qBittorrent sharing one netns; categories `complete/` + `incomplete/` on the single `/data` filesystem so *arr imports are hardlinks, not copies.
- **Avoid:** "download-stack", "qbittorrent-setup" for the whole plane; "VPN" alone for gluetun's firewall role.
- **Relations:** feeds `media-library` via *arr import; owned by `arr-movies-series` (L2/L3a) + `torrent-plane` skill; port-forward handoff via `/tmp/gluetun/forwarded_port`.
- **Flagged ambiguity:** none.

### media-stack — proposed (2026-11-10)

- **Definition:** The full *arr family (torrent-plane + Prowlarr + Radarr/Sonarr/Lidarr + consumers Jellyfin/Navidrome/Komga) on one `/data` volume, Tailnet-only UIs, ESO secrets.
- **Avoid:** "arr-stack" for a single app; "media-server" for the whole family.
- **Relations:** contains `torrent-plane`; libraries live in `media-library`.
- **Flagged ambiguity:** none.

### media-library — proposed (2026-11-10)

- **Definition:** `/data/media/{movies,tv,music,comics,manga}` on `longhorn-media-retain` (Retain + snapshots); managers RW, consumers RO; never split per type or per namespace. `comics/` + `manga/` are active (DECIDED 2026-11-16, SSOT `docs/guides/arr-stack-topology.md`); `anime/books/audiobooks` are reserved names, unscheduled.
- **Avoid:** one PVC per media type; cross-namespace PVC sharing.
- **Relations:** stored by `media-stack` managers; read by Jellyfin/Navidrome/Komga.
- **Flagged ambiguity:** none.

### torrent-provider — proposed (2026-11-10)

- **Definition:** A source a torrent client stack can obtain releases from over BitTorrent — public, semi-private or private trackers, plus their mirrors. It is the decision unit of `docs/guides/torrent-provider-criteria.md`: a provider is admitted or rejected as a whole, not per domain.
- **Avoid:** `provider` unqualified, `torrent indexer`, `source` (overloaded), and `tracker` when the umbrella is meant (Usenet indexers are providers of a different protocol, so the umbrella must be protocol-agnostic and explicit).
- **Relations:** implemented as one or more `indexer` entries; the site itself is a `tracker`; contributes a `domain-surface` and a `seed-obligation`. Upstream check: Prowlarr/Radarr/Sonarr standardise `indexer`, the BT ecosystem standardises `tracker` — no upstream term covers the public/private/Usenet decision unit, so this umbrella is ours.
- **Flagged ambiguity:** "provider" alone in this repo also names a VPN provider and an LLM provider; always qualify as `torrent-provider`.

### tracker — proposed (2026-11-10)

- **Definition:** The site or community endpoint that indexes torrents and tracks peers (public, semi-private, private). It is the thing you have an account or no account with.
- **Avoid:** using `tracker` for the Prowlarr configuration object (that is an `indexer`), and `tracker` for an entire source family (that is a `torrent-provider`).
- **Relations:** one `tracker` may be represented by several `indexer` definitions (e.g. two Kickass clones); several trackers may share one definition file family.
- **Flagged ambiguity:** "tracker" also appears in issue/incident contexts meaning a work tracker; qualify it there.

### indexer — proposed (2026-11-10)

- **Definition:** The Prowlarr configuration object bound to exactly one `indexer-definition`; the unit the *arr apps query, the unit that carries a priority, and the unit the CNP enumerates for egress. Upstream-standardised term (Prowlarr/Radarr/Sonarr), used here in the upstream sense.
- **Avoid:** `indexer` meaning the website (that is the `tracker`) and `indexer` meaning the upstream file (that is the `indexer-definition`).
- **Relations:** instantiated from an `indexer-definition`; belongs to a `torrent-provider`; sync level for downstream apps is `Add and Remove Only`.
- **Flagged ambiguity:** none when the Prowlarr object is meant; otherwise say tracker or definition.

### indexer-definition — proposed (2026-11-10)

- **Definition:** The upstream file that declares an indexer's links, privacy class and category mappings — a YAML file under `Prowlarr/Indexers/definitions/v11/` or a native C# class under `Prowlarr/src/NzbDrone.Core/Indexers/Definitions/`. It is the **only** sanctioned source of domains for CNP authoring.
- **Avoid:** inventing or copying domains from a website, a forum or a search result when a definition exists.
- **Relations:** source of truth for `indexer` identity and for the `domain-surface`; its active field is `links:` (YAML) / `IndexerUrls` (C#), never `legacylinks:`.
- **Flagged ambiguity:** none.

### coverage-gap — proposed (2026-11-10)

- **Definition:** A named, concrete release or artefact the operator cannot obtain with the currently admitted providers — the admission test for a new `torrent-provider` (gate G4 of the criteria guide). A category ("more music") is not a coverage-gap.
- **Avoid:** `need`, `interest`, `want` as substitutes for a named artefact.
- **Relations:** required input to provider admission; recorded in the ODD feature document with the admitted provider that closed it.
- **Flagged ambiguity:** none.

### domain-surface — proposed (2026-11-10)

- **Definition:** The complete set of active domains a `torrent-provider` contributes to the enumerated egress policy — exactly the `links:` list of its `indexer-definition`, excluding `legacylinks:`. It is both the CNP size and the future-maintenance cost of that provider.
- **Avoid:** `footprint`, `attack surface` (means something else here), and counting retired mirrors.
- **Relations:** consumed by the `toFQDNs` egress rule of the app's CNP; a large domain-surface is a scoring penalty in provider admission.
- **Flagged ambiguity:** none.

### seed-obligation — proposed (2026-11-10)

- **Definition:** The ongoing discipline a `tracker` requires to keep an account in good standing — minimum ratio, hit-and-run window, minimum seed time, freeleech share, bonus points. It is a recurring cost in disk and uptime, and the decisive gate when the node has one line and one shared disk.
- **Avoid:** `ratio economy`, `ratio` alone (ratio is one component), and `cost` unqualified (money is a separate axis).
- **Relations:** gate G3 of provider admission; interacts with the shared `/data` PVC budget and with the `torrent-plane` kill-switch means no-membership-without-VPN.
- **Flagged ambiguity:** "obligation" alone is overloaded with contract obligations; always qualify as `seed-obligation`.

### identity-plane — proposed (2026-11-11)

- **Definition:** The single deployment that answers the authentication question for the internal plane — `/api/authz/ext-authz` for edge enforcement plus the OIDC provider for apps that speak it — governed by one `access_control` policy in git. Today it is Authelia (`apps/authelia/`, ADR-119).
- **Avoid:** `SSO stack`, `auth proxy` (that is one mechanism, not the plane), `IdP` alone (describes only the OIDC half), and naming a product when the architectural role is meant.
- **Relations:** fronted by the `portal` host `auth.athanor.local`; enforces `protected-route`s; consumes `secret-payload` material via ESO; the exclusion list in ADR-119 §7 is part of its definition, not an exception to it.
- **Flagged ambiguity:** "SSO" alone is overloaded — it names the user-visible outcome (one login), not the component. Say `identity-plane` for the component.

### protected-route — proposed (2026-11-11)

- **Definition:** A route rule that carries an `ExternalAuth` filter (GEP-1494), so a browser request reaches the backend only after the identity plane answers `200`. Scoped **per route and per rule**, not per gateway and not per host.
- **Avoid:** `secured route`, `auth route`, `locked UI` — they hide which scope is meant.
- **Relations:** requires a `ReferenceGrant` line in `apps/authelia/base/networking/reference-grant.yaml` and a CNP lane admitting `fromEntities: [ingress, world, host]`; never applies to a host on the never-protect list (`docs/conventions/ui-authentication.md`).
- **Flagged ambiguity:** a host can serve a `protected-route` and an unprotected route at once (Forgejo UI vs its git API), so "protected host" is meaningless — always name the route rule.

### break-glass-revert — proposed (2026-11-11)

- **Definition:** The recovery operation for a `protected-route`: a git-committed removal of one route's `ExternalAuth` filter, reconciled by Flux, which restores that app's native login. Route-scoped by construction — there is no gateway-scoped equivalent, and adding one is a different decision with its own ADR.
- **Avoid:** `bypass`, `disable SSO` (unqualified), `fail-open` — the last one also names a behaviour the Gateway API does not define.
- **Relations:** the first recovery step in `docs/guides/sso-break-glass.md`; paired with per-app credentials staying configured (spec S2) so the reverted route is usable immediately.
- **Flagged ambiguity:** "break-glass" alone covers several mechanisms here (portal access, OpenBao root token, port-forward). Qualify the one meant.

### library-manager — confirmed

- **Definition:** the `*arr` app that owns one library's *decisions* — Radarr (films), Sonarr (series), Lidarr (music). It monitors wanted items, scores releases against a quality profile, hands the chosen release to a download client, then imports and renames the result. Indexing (Prowlarr), downloading (qBittorrent + gluetun) and playback (Jellyfin/Navidrome) are other planes.
- **Avoid:** "media server" (that is the consumer), "downloader", "indexer".
- **Relations:** `prowlarr` → `library-manager` → `download-client` → `consumer`. A `library-manager` is blind without metadata egress: a failed lookup is an egress question before it is a configuration question.

### quality-profile — confirmed

- **Definition:** the named policy a library manager applies to decide acceptability: the enabled quality ladder in order, the `cutoff`, `minFormatScore`, `cutoffFormatScore`, upgrade flags and language. Shipped as data (`apps/media/radarr/profiles/hd-bluray-web.spec.json`) and applied by `mise run radarr:profiles`, never clicked in.
- **Avoid:** "quality preset", "profile settings".
- **Relations:** a `quality-profile` carries one score per `custom-format`.

### custom-format — confirmed

- **Definition:** a named predicate over release attributes (title regex, resolution, codec, HDR, edition, group) carrying a score. Without the score it means nothing; the scores together are the algebra.
- **Avoid:** the bare initialism in prose; "filter", "rule".
- **Relations:** many `custom-format`s → one `quality-profile`. Negative scores (e.g. `BR-DISK`, `LQ`, `x265 (HD)` at −10000) are the blocklist half.

### cutoff — confirmed

- **Definition:** the quality at which upgrades stop for a profile.
- **Avoid:** "max quality", "target quality".
- **Flagged ambiguity:** `cutoff` (a quality) and `cutoffFormatScore` (a number) are different thresholds; always say which one is meant.

### root-folder — confirmed

- **Definition:** a directory a library manager is allowed to import into. It is **not discovered**: the directory existing on the claim is not enough, the manager must be told. Our apply script reconciles it from the spec.
- **Avoid:** "library path", "media folder".
- **Relations:** a `root-folder` lives inside the single `/data` mount so imports stay hardlinks (a `subPath` mount breaks that with `EXDEV`).

### homepage — proposed (2026-11-17)

- **Definition:** the single internal startpage panel (`gethomepage/homepage`, namespace `dashboard`, host `homepage.athanor.local` behind the `identity-plane`); the only dashboard `src/` workloads link into.
- **Avoid:** "dashboard" unqualified (Grafana also serves dashboards); `phosphor-icons/homepage` (an icon-family marketing site, not a panel).
- **Relations:** entries live in `apps/dashboard/homepage/base/config/services.yaml` / `bookmarks.yaml`; enforced by `protected-route`; `src/AGENTS.md` defines when an entry is owed vs declared absence.
- **Flagged ambiguity:** the Homepage `resources:` widget reports the panel container, never host hardware — host graphs belong in Grafana.

### dashboard-entry — proposed (2026-11-17)

- **Definition:** one Homepage card or bookmark pointing at a `src/` workload (`url:` + reachability), or a declared absence with reason in the operator README when the app has no HTTP UI.
- **Avoid:** inventing a Homepage service widget for an app that exposes no matching API; demanding an entry as a ship gate.
- **Relations:** child of `homepage`; alternative to silence is declared absence, never an empty card.
- **Flagged ambiguity:** none.

### dat — proposed (2026-11-18)

- **Definition:** an integrity manifest: a per-file list of name, size and checksum published by a manifest project. It is an independent integrity subject: it identifies bytes, it is not a source of bytes and it is not a reader catalog.
- **Avoid:** `ROM list`, `game catalog` (that is a reader catalog), `torrent list`, `DAT` as a synonym for a download source.
- **Relations:** consumed by hash-verifying writers before `promote`; index categories cannot replace a per-file integrity manifest. No cluster lane owns this term after ADR-139.
- **Flagged ambiguity:** uppercase `DAT` is the manifest; never use it for a database or a tracker definition.

### torznab — proposed (2026-11-18)

- **Definition:** the torrent-flavoured Newznab XML search API spoken by torrent indexers, Prowlarr, Jackett and BitMagnet.
- **Avoid:** `TorZNav`, `torrent API` unqualified.
- **Relations:** one of the API shapes normalised by Prowlarr; distinct from `newznab`.
- **Flagged ambiguity:** none.

### newznab — proposed (2026-11-18)

- **Definition:** the original Usenet indexer XML search API; the protocol shape that `torznab` extends for torrents.
- **Avoid:** using it for torrent indexers (that is `torznab`); `NZB` as a synonym for a torrent.
- **Relations:** historical parent of `torznab`; consumed by Usenet download clients, not by qBittorrent.
- **Flagged ambiguity:** none.

### metadata-enrichment — proposed (2026-11-18)

- **Definition:** the domain-agnostic protocol for separating regenerable metadata (P0/P1) from operator-owned knowledge (P3/P4); the plan lives in `docs/conventions/metadata-enrichment.md`, each lane instantiates it with its own table.
- **Avoid:** “filling in fields”, “scraping more metadata”, treating a reader's cache as operator knowledge.
- **Relations:** consumed by readers and the vault; never a writer of `media-library`.
- **Flagged ambiguity:** distinct from `dat`, which identifies bytes, not context.

### jellyfin — confirmed (2026-11-18)

- **Definition:** the L4 **reader** of `media-stack` — the video library server (`jellyfin/jellyfin`, namespace `media`, `jellyfin.athanor.local` on the `internal-gateway` listeners `http:80` **and** `websecure:443`). It renders `media/movies` + `media/tv` + `media/youtube` through `subPath` mounts with `readOnly: true`, so it never writes NFO, artwork or subtitles: the isolation is the mount, not a setting.
- **Avoid:** "media server" unqualified (the family has several); Plex/Emby as synonyms (different products); "Jellyfin library" when the on-disk subtree is meant (that is `media-library`).
- **Relations:** consumer of `media-library` in the mount contract (`docs/guides/arr-stack-topology.md`); the reader of `cine-harness`; its watch state feeds the vault stub (P4), and its subtitles come from Bazarr, never from Jellyfin itself.
- **Flagged ambiguity:** the `http:80` listener exists for the Roku client (which cannot validate the private CA) and is not a fallback — reading it as "http is optional" breaks the one client the L4 slice exists for.

### cine-harness — confirmed (2026-11-18)

- **Definition:** the movie lane end to end — P0/P1 identity and bibliography owned by Radarr under naming SSOT (`media/movies`), Jellyfin as L4 reader, Bazarr as the subtitle sidecar, and the watch state exported as a vault stub note (P4 owned, written by hand). "Harness" is literal: the library is a fixture the vault reads from, the vault is never read back.
- **Avoid:** "media harness", "film stack", "netflix clone"; using it for the whole `media-stack` (the harness is the cine lane of it).
- **Relations:** child of `media-stack`; specs in `odd/tasks/cine-harness-phase1.md`, decisions in `docs/research/cine-harness-decision.md`; registers `youtube-library`; enforces the compuerta ("un score sin su instrumento no es dato", "sin cita de dominio no entra").
- **Flagged ambiguity:** "Fase 1" always means the manifests slice (Radarr + Jellyfin + Bazarr), never the P2/P3 fetch plane, which is Fase 2.

### youtube-library — confirmed (2026-11-18)

- **Definition:** `/data/media/youtube`, ACTIVA since 2026-11-18 as its own `media-library` kind: `youtube/tv_shows/{show}/Season {yyyy}/sYYYY.eMMDDHH - {title}` — the ytdl-sub "TV Show by Date" preset, rendered by `jellyfin` as a **separate** library. Never merged into `movies/`.
- **Avoid:** `youtube/` inside `movies/` (contaminates P0 cine and breaks Radarr's naming SSOT); calling the preset "TV Shows" (it is TV Show by Date); inventing `youtube/{show}/…` depth 2.
- **Relations:** child of `media-library`; consumed by `jellyfin` (content type TV Show by Date); has no writer yet, so the directory is seeded `568:568` by ops (T0), never by an init container.
- **Flagged ambiguity:** none — but note that a Jellyfin library cannot share any part of another library's path, which is why the three roots must stay siblings.

### paperwork-custody — proposed (2026-11-24)

- **Definition:** the long-lifespan, low-volume practice of capturing personal bureaucracy (Factura E, receipts, medical and import paperwork) under canonical names, indexing it in a flat file, keeping text extractable, and mirroring the whole folder so it stays findable and verifiable without an always-on application. It names the functional gap paperless-ngx targets; folder + pinned CLI is its current implementation and a DMS is only a possible vehicle.
- **Avoid:** "DMS", "document management system", "paperless", "paperless-ngx", "document archive" and "recordkeeping" as names for the gap; "document vault" for the practice (that is the storage location); "filing" when the ten-year findability and verification contract is meant.
- **Relations:** implemented today by the folder + CLI convention in `docs/research/document-management-alternatives.md` and ADR-128; Papra, nexpaper and paperless-ngx are candidate vehicles, not the gap; distinct from `media-library` (media), from financial custody (asset control) and from PKM `anclaje` (note placement).
- **Flagged ambiguities:** "custody" alone means financial custody here, so always qualify `paperwork-custody`; "archive" alone means the stored artifact, not the practice. Upstream `records management` / ISO 15489 is institutional compliance, deliberately narrower here to personal, low-volume and app-independent findability.
- **Status:** proposed (2026-11-24); human confirmation is still required before it becomes canonical.

### false clean — confirmed

- **Definition:** A verification result that reports no findings without proving it covered the full input: output truncated by `| head`, a path set silently skipped (`rg` ignoring dotted directories or `.gitignore`), a search over a path that does not exist, or an exit code swallowed by a pipe or `|| true`. The transcript is indistinguishable from a genuinely clean result.
- **Avoid:** "clean", "no findings", "nothing there" when coverage is unproven; "false positive" (a different failure — a hit that should not have matched).
- **Relations:** the antidote is *proven coverage* — counts (`rg -c`, `rg -l | wc -l`), a recorded `known-red baseline`, or a GATE that can actually fail. Companion behavioural term: `rule skip`. Coined 2026-11-25 from a truncated search that reported a manifest clean which it had never printed (`docs/til/2026-11-25-false-clean-search.md`).
- **Flagged ambiguity:** the word "clean" is used for both states. Say **`proven clean`** or **`false clean`**, never bare "clean", when the claim feeds a decision.

### rule skip — proposed

- **Definition:** An agent does not execute a rule that is present in its own context and applicable to the action it is taking, and its output does not reveal the omission. Distinct from a `knowledge gap` (the rule was never supplied), from `scope` (the rule did not apply), and from `prompt injection` (the input was adversarial).
- **Avoid:** "harness bypass" / "agentic harness bypassing" — nothing is bypassed: no control was circumvented, an available instruction was skipped and the output hid it. Also avoid "hallucination": the rule was real.
- **Relations:** observable only through `false clean` evidence or a GATE that can fail; the mitigation is mechanical (counts, checks with a real failure mode), not more prose, because the rule was already prose. Closest established external concepts are instruction-following reliability, "lost in the middle", and context rot — none of them names the self-concealing output.
- **Flagged ambiguity:** `proposed` because no fixed industry term exists for this; promote to `confirmed` only once it is used in a review verdict, not merely in doctrine.

### pairing — confirmed

- **Definition:** the mutually-confirmed exchange of device identities that creates a durable, **unscoped** trust relationship between two endpoints, after which those endpoints authenticate each other by *pinned identity* rather than by a credential per action. The human confirmation happens once, on both sides; revocation is an explicit unpair from either side.
- **Avoid:** "login", "link", "connect" (unqualified). Each names something else: login is authentication per session, link is a URL-level association, connect is transport reachability. None of them implies a durable capability grant.
- **Relations:** distinct from `preauth key` (Tailscale/headscale: a single-use enrolment token that *creates* a node, not a mutual trust), from `SSH host key trust` (TOFU on one key, no human confirmation on both sides), from `OIDC client` (delegated authorization with scopes), and from `token` (a per-action credential, scoped and revocable). Canonical use in this homelab: the device-integration bridge (ADR-156), where **pairing is a sudo-like capability grant** — permanent, unscoped, and bounded only by which plugins are enabled on each side.
- **Flagged ambiguity:** "pairing" is overloaded across at least four transports with different trust models — Bluetooth (link keys), Tailscale (preauth + node keys), SSH/Forgejo (key trust), and KDE Connect (mutual certificate pinning). Always qualify as `<transport> pairing`, and state what a paired peer is allowed to do, because the word says nothing about scope.

## Rejected terms

| Term | Reason | Date |
|------|--------|------|
| container-pipeline | Synonym of `image-pipeline`; forbidden per S3. | 2026-10-31 |
| image-build | Synonym of `image-pipeline`; forbidden per S3. | 2026-10-31 |
| harness bypass / agentic harness bypassing | Names the wrong mechanism: no harness control was circumvented. An instruction available in context was skipped and the output hid it — use `rule skip` (proposed) for the behaviour and `false clean` for the evidence defect. | 2026-11-25 |
