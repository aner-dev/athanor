# vmsingle-otel-cnp-port-alias — the post-NAT port the collector lane never had

Second defect found while verifying the OTLP metrics repair (#346). The endpoint path is now right and the collector posts to `…:8428/opentelemetry/v1/metrics`, but the request **times out** instead of being refused — the signature of a Cilium DROP, not a wrong URL (a bad path answers 400 immediately; measured).
Branch: `fix/vmsingle-otel-cnp-port-alias` from `forgejo/main@ba00ca0c`. Worktree: `~/workspaces/homelab.fix-vmsingle-otel-cnp-port-alias`.
TDD: n/a (network policy). Verification: the exporter's own counters must flip (`sent` > 0, `send_failed` stops climbing) and the CI series must appear — the same measurement that exposed it.
Delivery: single PR (two files, one lane each half).

## Specs

- S1 (continuity of the authorized objective): make the CI pilot's per-job metrics actually arrive. PR #346 fixed the URL; this fixes the policy that drops the request. User verbatim, latest instruction: "#346 mergeado, tira post-merge".
- S2 (measured defect): `cnp-victoriametrics-pipeline` admits the collector on `:8428` only. The vmsingle Service exposes `:8428` as an alias of the container's `:8429`, and Cilium evaluates `toPorts` **post-NAT** — so the packet is checked against `:8429`, matches nothing, and is dropped. The same file already carries this exact lesson for the grafana lane (both ports, with a live-proven note) and explicitly records "Same alias bug exists in the otel-collector lane below — recorded as drift for its owning ODD, not fixed here".
- S3 (symmetric half): the collector's own egress lane 4 allows `:8428` only, and its comment claims the destination half "already exists" on `:8428`. Both halves need both ports, exactly as the grafana precedent does.
- S4 (no widening): add the port alias only. No new peers, no namespace/zone change, no port beyond `8429`.

## Tasks

- [ ] T1 (route: direct-inline): tracker + branch. Commit: this commit.
- [x] T2: destination half — add `8429` to the collector lane in `cnp-victoriametrics-pipeline`, and replace the drift comment with the record of this fix. Commit: this commit.
- [x] T3: source half — add `8429` to the collector's egress lane 4 and correct its comment. Commit: this commit.
- [ ] T4: verify live after merge — `otelcol_exporter_sent_metric_points` > 0, `send_failed` stops climbing, `forgejo_ci_*` series queryable, and the label/name mapping finally readable (the pilot's last open unknown). Commit: pending (evidence in Log).

## Log

- L1 (2026-11-09, finding): after #346 merged and the collector rolled with the corrected endpoint (`…:8428/opentelemetry/v1/metrics` visible in its own error log), exports still failed — but with `context deadline exceeded`, never a 4xx. A wrong path answers fast (probed: `400 unsupported path requested`), so the new symptom is a drop. Root cause found in `cnp-victoriametrics-pipeline` (collector lane: `:8428` only) and confirmed by the repo's own drift note plus the grafana lane precedent.
- L2 (2026-11-09, why the drift note was right to exist): this is the same class of defect as the grafana `:8428`-vs-`:8429` incident (T6, 2026-10-30) — the service-port alias means the policy port and the listening port differ. The metrics leg was never exercised end-to-end, so its lane was never proven either; the path bug (#346) hid it, because a doubled path and a dropped packet both surface as a timeout.
- L3 (2026-11-09, offline validation): both `kustomize build` trees green; the built policies show the pair on both halves (`cnp-victoriametrics-pipeline` collector lane and `otel-collector-cnp` vmsingle egress = 8428 + 8429); `kubeconform` strict over the collector tree = 7 resources, 0 invalid. Over the victoriametrics tree one resource is flagged invalid (`ntfy-webhook-auth`, a SOPS-encrypted Secret whose `sops:` field is not in the upstream schema) — pre-existing, untouched by this change, and the same class every local full-tree validation hits.
