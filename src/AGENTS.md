# `src/` Lane — First-Party Apps (normative; see ADR-074)

Default: no application code outside `src/`. Inside `src/`, each app follows
this contract. Rationale and rejected alternatives: ADR-074 + session draft.

## What may live here

`src/<app>/` with: nested `AGENTS.md` (language, build, test), `Containerfile`,
sources, tests, operator `README.md` (what it does, resources, how to run).
Nothing else at `src/` root except this file.

## Hard rules

1. **Flux blindness.** No Kustomization anywhere may reference `src/`.
   Verify: `rg "src/" apps clusters infrastructure` returns nothing.
   CI asserts this on every PR touching `src/`.
2. **Path-filtered CI.** `src/<app>/**` changes run only the app pipeline
   (lint → test → build → push OCI with tag + digest). IaC validation
   (L1–L6) does not trigger on `src/`-only changes.
3. **Exit contract.** An app is deployable only with: digest-pinned image in
   the single registry (Forgejo first), declared `requests`/`limits` per
   `docs/conventions/hardware-limits.md`, operator README. Without these it
   is a loose script, not a homelab app — it does not ship.
4. **No secrets in code.** Reference-only (ExternalSecret / store refs);
   values never in `src/`.
5. **One behavior per image.** No shared libraries across apps until the
   third app needs them (rule of three); duplicate first.

## Single registry

Forgejo container registry is the default push/pull target. If pull-through
mirroring is ever needed (closed-homelab program), that is a separate ADR —
not per-app improvisation.

## Homepage entry (optional, never a gate)

Workloads that serve an HTTP UI MAY add a link in
`apps/dashboard/homepage/base/config/services.yaml` (or `bookmarks.yaml`)
with `url:` + reachability (`ping:`). CLI tools, libraries, and static
sites without dynamic state SHOULD declare absence in the operator README
instead of adding a card (precedent: `src/personal-site/README.md:12`
"No dashboard (static, no `/metrics` — declared absence)").
A missing homepage entry never blocks ship (hard rule 3 is unchanged);
a widget claiming metrics the app does not expose is a defect — link or
declare absence, never invent a widget.

## Reviews

App PRs review code + tests. IaC PRs review manifests. Mixed PRs are split
unless app + its deploy manifest change atomically (then both lanes review).

## Docs ladder (normative; see ADR-109)

Every `src/<app>/` climbs the same ladder. Each rung is earned, never
prefilled — an empty rung is a lie, a missing earned rung is debt:

- **L0 — operator README (required).** Exit contract: what it does,
  resources, how to run. No README, no ship (hard rule 3 above).
- **L1 — TIL (when it bit you).** Non-obvious breakage, gotcha, or
  workaround discovered while building or operating the app. Dated entry
  in `docs/til/` + index row. If it didn't surprise you, it isn't a TIL.
- **L2 — ADR (when it constrains the future).** A decision later work must
  obey or explicitly supersede: crossing lanes, setting precedents,
  closing options. Follows ADR-053 lifecycle + ADR-055 governance +
  atomic INDEX update. A choice you could reverse next week without
  telling anyone is not an ADR.
- **L3 — portfolio case (curated, not automatic).** Only via
  `docs/portfolio/content-spec.md` allowlist rules (redaction §2,
  allowlist-of-paths §3). Shipping code earns nothing here; curation does.

Decorative inheritance: a `src/` app with UI MAY reuse
`docs/conventions/visual-identity.md` (palette, ☿ emblem) and MUST NOT
mint competing symbols without amending that file.
