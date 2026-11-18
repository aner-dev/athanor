# ADR-047: S3 Bucket Taxonomy Expansion

* **Status:** Accepted
* **Deciders:** DevOps / Platform Team
* **Date:** 2026-08-23
* **Supersedes:** [ADR-034](034-rustfs-s3-buckets-naming-convention-standard.md)

## Context and Problem Statement
ADR-034 defined a 2-bucket taxonomy (`athanor-backups`, `athanor-media`). As the cluster workloads expanded to include personal media servers (Audiobookshelf, Arr stack), Forgejo, Linkding, RSS feeds, and personal family media, storing all data under two umbrella buckets creates security risks (over-privileged access for media tools) and inefficient offsite backup bandwidth usage (backing up re-downloadable Arr stack media alongside irreplaceable family media).

## Decision Outcome
Chosen option: **4-Bucket Domain-Driven Taxonomy** to strictly isolate access controls, lifecycle rules, and offsite backup pipelines.

### New Bucket Taxonomy
1. `athanor-backups`: System-level dumps (Postgres CNPG, OpenBao raft, Longhorn, VictoriaMetrics). High rotation / retention rules.
2. `athanor-vault`: Personal photos, videos, and sensitive documents. Highly encrypted, immutable, strictly backed up offsite.
3. `athanor-media`: Scraped/automated media (Arr stack, Audiobookshelf, Miniflux assets). High throughput, no offsite backup needed.
4. `athanor-public`: Public assets, avatars, blog media. Unauthenticated ingress read-access.

## Consequences
* **Positive:**
  * Strict blast radius control (an compromised Arr container cannot wipe personal vault data).
  * Reduced backup costs (only `athanor-backups` and `athanor-vault` are mirrored offsite).
  * Granular S3 lifecycle policies per domain.
* **Negative:**
  * Requires updating the S3 provisioning bootstrap job to create 4 buckets and credentials.

## Related

- **Narrowed by [ADR-129](129-arr-stack-games-leg.md)** for the `irreplaceable` lifecycle class
  (save-states, BIOS/firmware, stateful app DBs). The four-bucket taxonomy, its access
  isolation and "no offsite for re-downloadable media" stand unchanged: only the
  membership of the re-downloadable class is corrected, and the irreplaceable class
  mirrors to `athanor-vault` (strict-offsite, immutable), never `athanor-media`.
  This decision stays `Accepted`.
