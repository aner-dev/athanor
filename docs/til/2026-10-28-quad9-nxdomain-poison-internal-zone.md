# TIL: Quad9 NXDOMAINs your internal zone — fallback resolvers are poison

**Date:** 2026-10-28 · **Track:** ci-dns-blocky-ha (follows ci-flake-hardening)

## What happened

CI jobs died in ~1 s with `Could not resolve host: forgejo.athanor.local
(Domain name not found)` at ~25 %/job. The workflows were innocent (their
steps never executed); the runner's pre-step fetch died first.

## Surprise

Two compounding facts, both measured:

1. The job container has ONE nameserver (pasta forwarder → host
   resolv.conf: Blocky first, Quad9 second). Any Blocky blip fails over to
   Quad9.
2. Quad9 answers **NXDOMAIN** for `*.athanor.local` — and NXDOMAIN is
   definitive: glibc never retries the next server. A transient upstream
   blip becomes a definitive negative answer.

So the second resolver — added for resilience — is what converts a
millisecond Blocky hiccup into a dead CI job. And the single Blocky replica
guaranteed those hiccups on every restart.

## Rule

- Critical internal DNS gets 2+ replicas + PDB (ADR-102); a lone resolver
  plus a public fallback is worse than the lone resolver alone, because the
  fallback actively lies about your zone.
- A fallback resolver is only safe if it can never authoritatively deny
  your names — public DNS cannot satisfy that for private zones.
- Recorded in `docs/conventions/forgejo-ci-self-healing.md` §10.
