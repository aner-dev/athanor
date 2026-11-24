# ODD: librarr-books-engine — acquisition writer for books
Status: Active — branch `feat/librarr-books-engine`, stacked on `refine/offrepo-research-index@56e304505` (parent cleanup must land first). No live cluster, no push, no PR.

## Specs
- S1: "ok, entonces tenes data suficiente para planear el ODD de librarr? 3.1: se requiere AA y z-library integration en su config? no sabía! como?"
- S2: "O sea que Conga es objetivamente superior también para EBUX, teniendo en cuenta Metadata Enrichment, UI personalization, management, etc. ¿Verdad? y si es así, tenemos toda la data final para crear los ODD y ejecutarlos en paralelo ahora con sub-agentes? si es así, ejecutá!"
- S3: "No quiero tener guides o referencia a NADA ilegal en el homelab/ repo." — parent slice already cleaned HEAD; this slice must not reintroduce literals.
- S4: librarr is the writer only. Custom `LIBRARR_SOURCES_PATH` registry with Torznab/Newznab (Prowlarr) only; no denied acquisition sources or social-catalog import surfaces (See XREF-001 / XREF-002). Reader stays Komga (ADR-133 writer/reader split).
- S5: ADR-113 chart vehicle (no upstream Helm chart → bjw-s app-template), namespace-contract, CNP namespace-prefixed matchLabels, k3d/local validation before any live work.

## Tasks
- T1 (S4,S5): read skills `app-template-workload`, `helmrelease-baseline`, `storage`, `namespace-contract`, `design-cilium-policy`, `internal-app-exposure`; author `apps/media/librarr/base/**` with HelmRelease, config map carrying the restricted sources registry, storage, CNP, Service/HTTPRoute and ESO secret references following the media namespace mold. Route: worker.
- T2 (S4,S5): `apps/media/librarr/production/**` + wiring in `apps/media/production/kustomization.yaml`, RecurringJob backup group, README and `docs/research/librarr-integration.md`. Route: worker.
- T3 (S4,S5): `odd/librarr-books-engine/testing-plan.md` + local gates (kustomize, kubeconform, CNP preflight, no banned literals, no secret material). Route: worker.
- T4 (S1,S2): record the answered question — the denied sources are NOT required; they are removed by the custom registry, not by leaving env keys empty. Route: parent.
- T5 (S1-S5): commit the slice on this lane, record SHA, close. Route: parent.

## Log
- L1 (user, verbatim): "ok, entonces tenes data suficiente para planear el ODD de librarr? 3.1: se requiere AA y z-library integration en su config? no sabía! como?"
- L2 (user, verbatim): "O sea que Conga es objetivamente superior también para EBUX, teniendo en cuenta Metadata Enrichment, UI personalization, management, etc. ¿Verdad? y si es así, tenemos toda la data final para crear los ODD y ejecutarlos en paralelo ahora con sub-agentes? si es así, ejecutá!"
- L3 (correction): Komga is not objectively superior in EPUB UX (Kavita is richer); Komga wins on operational cost and integration. Reader decision stays Komga; Kavita remains rejected unless a new ADR supersedes the topology.
- L4 (evidence): librarr v1.5.0 MIT, no embedded registry, `LIBRARR_SOURCES_PATH` takes precedence over URL/default/cache; upstream search for the denied source has been blocked since Aug 2026; the default registry includes denied sources and fallback mirrors. Verbatim research retained in Engram topic `arr-stack/book-engine-verdict`.
