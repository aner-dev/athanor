# Ente Photos deployment decisions — T9 reference

One architectural decision needs an ADR (chart vehicle → ADR-146, Proposed). Every other open point is either already governed by an existing ADR or waits on a human/live input; this matrix states which.

Scope: S1/T9 only. This is a decision matrix, not a set of new ADRs. It authors no YAML, makes no live call, and contains no secret value or credential. Evidence labels: `[repo]` = `path:line` in this worktree; `[official]` = Ente upstream URL; `[third-party]` = the community-chart metadata supplied in the ADR-writer brief; `PROVISIONAL` = repo evidence only, no live verification; `UNDECIDED` = no human or live value has been supplied.

## Quick path

1. **Chart vehicle:** use bjw-s app-template, not the community Ente chart; the sole ADR is [ADR-146](../adr/146-ente-photos-deployment-vehicle.md) (Proposed, written in parallel under T8).
2. **Everything else:** read the decision matrix below — each row is either governed by an existing ADR or explicitly gated on a human/live input. No row here creates a new ADR.
3. **Before T2:** collect the checklist inputs. Until they exist, T2 stays blocked and no value is silently inherited.
4. **Verification status:** live route, S3 endpoint, `/metrics`, target UP and Hubble drops are `PROVISIONAL`/`UNDECIDED`; this reference performs no cluster access.

## Details

**Chart vehicle trade-offs**

| Axis | Community Ente chart | bjw-s app-template | Evidence |
| :--- | :--- | :--- | :--- |
| Upgrade burden | Chart `v0.2.0` with `repository.official:false` `[third-party]` and described as community-maintained `[official]`; upgrade cadence is owned outside this repo. | Shared OCI pin is repo-owned and upgraded once for all consumers. | `[third-party]` chart v0.2.0 / ADR-writer brief; `[official]` <https://help.ente.io/self-hosting/>; `[repo]` `docs/conventions/chart-vehicle.md:7-9`, `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:8-17` |
| Image pinning | `appVersion: latest`, no digest `[third-party]`; the runtime bytes are not reproducible from the pin. | Exact image tags required; shared chart digest `sha256:0e13b145…ff63a`. | `[third-party]` ADR-writer brief; `[repo]` `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:13-17`, `.agents/skills/app-template-workload/SKILL.md:27` |
| External Postgres/CNPG fit | `[third-party]` brief shows no repo-governed CNPG contract; chart metadata alone does not establish a Barman/CNPG lane. | Museum/web/config and CNPG `Cluster` are hand-authored in `base/`, so ADR-145 and Barman-only ownership stay enforceable. | `[third-party]` ADR-writer brief; `[repo]` `docs/adr/145-one-strict-local-stateful-storage-class.md:29-31`, `odd/tasks/ente-photos-deployment.md:48` |
| External S3/RustFS fit | `commonLabels`, `networkPolicy` and `ServiceMonitor` are exposed `[third-party]`; S3 endpoint choice remains a live read, not a chart value. | Hand-authored Museum/web/config lets the endpoint be chosen in the deployment slice without chart defaults; no endpoint value is chosen here. | `[third-party]` ADR-writer brief; `[official]` <https://help.ente.io/self-hosting/administration/object-storage>; `[repo]` `odd/tasks/ente-photos-deployment.md:51,65` |
| Secret/ESO fit | Inline secrets accepted `[third-party]` — incompatible with the house shape rule. | Values subset forbids `secrets` and `serviceAccount`; ESO/OpenBao `ExternalSecret` is hand-authored and shape-only. | `[third-party]` ADR-writer brief; `[repo]` `docs/adr/088-secret-payload-contract.md:27-31`, `.agents/skills/app-template-workload/SKILL.md:37` |
| CNP/label SSOT fit | `commonLabels` plus `networkPolicy` exposed `[third-party]`; duplicates ADR-045 label SSOT and renders policy from values, against ADR-113. | Values subset forbids `ingress`, `route`, `networkpolicies` and `serviceMonitor`; CNP and labels live in their owning files. | `[third-party]` ADR-writer brief; `[repo]` `docs/adr/045-SSOT-kustomization-labels.md:31,35`, `docs/conventions/chart-vehicle.md:16`, `.agents/skills/app-template-workload/SKILL.md:33-35` |
| Overlay fit | Chart-version-specific values shape; overlay review depends on third-party key changes. | `base/` holds shape and `production/` holds env-only instantiating values; hand-authored files follow repo convention. | `[third-party]` ADR-writer brief; `[repo]` `docs/conventions/kustomize-overlays.md:12,18,34`, `odd/tasks/ente-photos-deployment.md:32` |
| Observability | `ServiceMonitor` exposed `[third-party]`; repo uses VM-native scraping, not per-chart monitors. | `serviceMonitor` forbidden in values; `VMServiceScrape` plus pod scrape label only if an endpoint exists, otherwise a recorded absence. `PROVISIONAL` — no cluster access. | `[third-party]` ADR-writer brief; `[repo]` `.agents/skills/app-template-workload/SKILL.md:35`, `odd/tasks/ente-photos-deployment.md:53` |
| Family config | `[third-party]` v0.2.0 values surface not shown to carry this repo's admin/registration contract. | Hand-authored `museum.yaml`/config; `internal.admins`, registration and `apps.*` remain human/runbook inputs, not invented values. | `[third-party]` ADR-writer brief; `[official]` <https://help.ente.io/self-hosting/administration/users>; `[repo]` `odd/tasks/ente-photos-deployment.md:24,60` |
| Pin/CVE exposure | `appVersion: latest` with no digest `[third-party]`; CVE findings cannot be tied to reproducible runtime bytes. Risk assessment only — no CVE scan was run. | Shared OCI digest plus exact image tags make the scanned artifact reproducible. No CVE result is claimed. | `[third-party]` ADR-writer brief; `[repo]` `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:17`, `.agents/skills/app-template-workload/SKILL.md:27` |
| Reversibility | Swapping the chart source back is possible, but chart-rendered labels, policy and secrets would need cleanup. `PROVISIONAL` — no cutover measured. | Each Museum/web/config/CNPG/ESO/CNP/route file is independently changeable, at the cost of more hand-authored YAML. `PROVISIONAL` effort estimate. | `[third-party]` ADR-writer brief; `[repo]` `odd/tasks/ente-photos-deployment.md:47`, `docs/conventions/chart-vehicle.md:7-9` |

Verdict: **bjw-s app-template** for Ente Photos. The community chart's exposed `commonLabels`/`networkPolicy`/`ServiceMonitor`, inline-secret acceptance, `appVersion: latest` and absent digest conflict with the repo's SSOT, ESO and pin rules. This is the only point escalated to an ADR: [ADR-146](../adr/146-ente-photos-deployment-vehicle.md) (Proposed, parallel T8). No other row below receives an ADR number.

**Decision matrix — all other points**

| Point | Decision or recommendation | Evidence | Owner | Gate | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Storage class + backup | CNPG `storage`/`walStorage` on `longhorn-strict-local`; Barman is the ONLY Postgres plane → `s3://athanor-backups/ente/`; encrypted blobs in `athanor-vault`, never `athanor-media`. | `[repo]` `docs/adr/145-one-strict-local-stateful-storage-class.md:29-31`; `docs/adr/047-rustfs-s3-buckets-naming-convention.md:15-17`; `odd/tasks/ente-photos-deployment.md:48` | `storage` skill / T3 | Restore drill + T6 evidence | Governed by ADR-145/047; live PVC/engine state `PROVISIONAL` |
| Exposure + endpoint hostname | Exposure is Tailnet-only: no public HTTPRoute, no `external-gateway` parentRef. Hostname/MagicDNS name is not chosen here. | `[repo]` `docs/conventions/website-exposure.md:17,19`; `odd/tasks/ente-photos-deployment.md:59` | Human (hostname) + `internal-app-exposure` | T4 route/CNP review | Exposure governed; hostname `UNDECIDED` |
| CORS `AllowedOrigins` + `Content-MD5` and `apps.*` | Align CORS with the deployed Museum build and review `apps.*`; no header or key value is assumed. | `[official]` <https://help.ente.io/self-hosting/administration/object-storage>; `[repo]` `odd/tasks/ente-photos-deployment.md:21,60` | Human / T4 operator | Runbook gate: live CORS check + `apps.*` review | `UNDECIDED` — gate not run |
| `db.sslmode` | `[official]` Ente config documents `disable` as default. Recommendation only: decide explicitly during T4; do not silently inherit the default. No value adopted. | `[official]` <https://help.ente.io/self-hosting/administration/config>; `[repo]` `odd/tasks/ente-photos-deployment.md:61` | Human + T4 config | T4 config review | `PROVISIONAL` — no value chosen |
| Registration policy + admin identities | One self-hosted account per person with a compartment-unique credential (R1); admin via `internal.admins` in `museum.yaml`; CLI cannot create accounts. Identities stay human-owned, never in git/chat. | `[official]` <https://help.ente.io/self-hosting/administration/users>, <https://ente.com/help/cli/admin>; `[repo]` `odd/tasks/ente-photos-deployment.md:24,62` | Human / T5 | Per-person KeePass ceremony; registration policy approval | `UNDECIDED` — human values withheld |
| Per-person quotas + sizing | `ente admin user update-subscription --storage/--expires/--no-limit` `[official]` is the quota mechanism; sizes and growth headroom are human inputs. | `[official]` <https://ente.com/help/cli/admin>; `[repo]` `odd/tasks/ente-photos-deployment.md:63-64` | Human / T5 | Quota + sizing approval | `UNDECIDED` — values not supplied |
| S3 endpoint reachability from phone | `[official]` presigned URLs embed the S3 endpoint; it must resolve from Museum and the Android client (never `localhost:3200`). No endpoint value is chosen. | `[official]` <https://help.ente.io/self-hosting/administration/object-storage>; `[repo]` `odd/tasks/ente-photos-deployment.md:51,65` | `storage` + T4 | Live endpoint read + Android fetch | `UNDECIDED` — live read unavailable |
| Observability | `VMServiceScrape` + pod scrape label if `/metrics` exists; otherwise record its absence. No target-UP or Hubble claim here. | `[repo]` `odd/tasks/ente-photos-deployment.md:53`; `.agents/skills/app-template-workload/SKILL.md:35` | T4 observability + `design-cilium-policy` | Target UP + zero Hubble drops | `PROVISIONAL` — no cluster access |
| Restore-drill owner/date + Android proof | Human supplies owner/date; drill pairs a DB PITR point with the matching object generation and proves a known photo decrypts with the owner's key, plus an Android upload/recovery proof. | `[official]` <https://ente.com/help/self-hosting/administration/backup>; `[repo]` `odd/tasks/ente-photos-deployment.md:18,66` | Human operator / T6 | Documented drill + Android proof | `UNDECIDED` — owner/date absent; no production-ready claim |
| ADR-113 ambiguity resolved by ADR-146 | ADR-113's "native if a chart exists" default is narrowed for this workload by ADR-146: community chart rejected, app-template selected. No other row gets a new ADR. | `[repo]` `docs/adr/113-chart-vehicle-default.md:13`; `docs/conventions/chart-vehicle.md:3,7-9`; `odd/tasks/ente-photos-deployment.md:47`; `[third-party]` ADR-writer brief | ADR writer + parent review | ADR-146 review + `scripts/check-adr.sh` | Proposed — ADR-146 not final |

**Already governed — no new ADR**

| ADR | Scope | One-line rule |
| :--- | :--- | :--- |
| ADR-045 | Labels | Kustomize `labels:` transformer is the sole governance-label engine; remove chart `commonLabels` (`docs/adr/045-SSOT-kustomization-labels.md:31,35`). |
| ADR-047 | Buckets | Personal encrypted photos/videos → `athanor-vault`; Postgres dumps → `athanor-backups`; scraped media → `athanor-media` (`docs/adr/047-rustfs-s3-buckets-naming-convention.md:15-17`). |
| ADR-052 | S3 labels | Namespace `athanor.io/s3-client: "true"` plus pod `athanor.io/requires-s3: "true"` via `inheritedMetadata.labels` (`docs/adr/052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md:29-30`). |
| ADR-088 | Secret payloads | Shape in `contracts/contract.yaml`; material in OpenBao only; `ExternalSecret` manifests are projections (`docs/adr/088-secret-payload-contract.md:27-31`; `docs/conventions/external-secrets-contract.md:27-29`). |
| ADR-113 | Chart vehicle default | Vendor chart wins, else app-template, raw only for the CronJob/static-route class (`docs/adr/113-chart-vehicle-default.md:13`); ADR-146 handles this workload. |
| ADR-145 | Storage class | One stateful class, `longhorn-strict-local`; Barman remains sole Postgres PITR plane (`docs/adr/145-one-strict-local-stateful-storage-class.md:29-31`). |
| ADR-087 | Base integrity | Branch ancestry and tree drift are machine-verified with `scripts/check-base-integrity.sh` before push (`docs/adr/087-base-integrity-is-machine-verified.md:56,84`; `odd/tasks/ente-photos-deployment.md:37`). |

## Checklist

- [ ] Deployment Intent block supplied (`odd/tasks/ente-photos-deployment.md:57`).
- [ ] Final app endpoint hostname + MagicDNS name supplied; Tailnet-only stays fixed (`:59`).
- [ ] Museum build's `Content-MD5` requirement, exact `AllowedOrigins` origin and `apps.*` keys supplied (`:60`).
- [ ] `db.sslmode` choice recorded explicitly, not inherited silently (`:61`).
- [ ] Registration policy + admin identities supplied; no credential or recovery-key value in chat or git (`:62`).
- [ ] Per-person quota sizes and data sizing/growth headroom supplied (`:63-64`).
- [ ] S3 endpoint live read completed; Android reachability verified (`:51,65`).
- [ ] Restore-drill owner/date and Android upload/recovery proof supplied (`:18,66`).
- [ ] Live route absence, `/metrics` probe, target UP and Hubble drops verified outside this reference (`:53,67`).
- [ ] ADR-146 reviewed and accepted by parent (T8); no extra ADR number minted.
- [ ] No YAML, manifest, secret value or live access authored by this T9 reference.

## Next step

T2 remains blocked until the human supplies the checklist inputs. Once they land, the deployment slice applies the app-template path under ADR-146 and closes the T3–T6 gates. This reference is the map only: no YAML and no live access.
