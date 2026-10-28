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

## Reviews

App PRs review code + tests. IaC PRs review manifests. Mixed PRs are split
unless app + its deploy manifest change atomically (then both lanes review).
