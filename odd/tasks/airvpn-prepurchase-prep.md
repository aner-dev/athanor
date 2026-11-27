# ODD: AirVPN pre-purchase prep (movies-only)

Status: Closed. Date: 2026-11-20. Branch `docs/airvpn-prepurchase-prep` from `forgejo/main@defda7197`.
Lane: L2-L3 local — docs/values-only: no CNP change, no live cluster, no secret material, no replica flip.
Delivery: single-pr (docs + comment-only manifest); work-unit commits, signed `git commit -S -s`.

## Specs

- **S1** (user verbatim): "podemos o Incluso debemos hacer todas esas operaciones y ejecutarlas antes de comprar la VPN ya que todavía no tengo la BPN comprada y me gustaría ejecutar todo lo necesario antes de ya estar consumiendo el primer mes de Air VPN"
- **S2** (operator selection, verbatim): "Prep movies-only ya" — "Contrato en dry-run, tests offline, docs y manifiestos con qBit en replicas 0. Sin Sonarr ni proveedor TV."
- **S3** (user verbatim, scope inherited from the prior diagnosis): "qBit sigue en replicas: 0; faltan WireGuard keys vía contract/converge, reservar y bindinguear el puerto estático, secrets, egress de swarm en la CNP, wiring de Prowlarr como indexer y de qBit como download client de Radarr. Para series hay un bloqueo extra: no hay Sonarr y no hay torrent-provider de TV general admitido (EZTV/1337x/TPB quedan fuera). Para películas, en cambio, Radarr y el plumbing ya están."

## Tasks

- T1 — S1-S3 — Recreate the gluetun secret-contract proposal under `/tmp` and prove it with `contract:apply --dry-run`; record shape evidence only, never values, never edit `contracts/contract.yaml`. Route: inline. Commit: b761745d.
- T2 — S1-S2 — Run the offline proofs (`tests/scripts/test-pf-update.sh`, `scripts/airvpn-reissue.sh --self-test`) and record exit codes/counts. Route: inline. Commit: b761745d.
- T2b — S1-S2 — Fix the stale `SCRIPT=` path in `tests/scripts/test-pf-update.sh` (namespace migration moved `pf-update.py` to `apps/media/`), then rerun the RED case to green. Route: inline. Commit: b761745d.
- T3 — S1-S3 — Add a pre-purchase readiness section to the existing `docs/guides/airvpn-activation-runbook.md` and a cross-reference at the qBit `replicas: 0` hold; no new runbook. Route: inline. Commit: fb8ccfe4.
- T4 — S1-S3 — Closeout: base integrity, doc-link and diff checks, commit evidence per task, terminal tracker state. Route: inline. Commit: this closeout commit.

## Log

- L1 (user verbatim): "podemos o Incluso debemos hacer todas esas operaciones y ejecutarlas antes de comprar la VPN ya que todavía no tengo la BPN comprada y me gustaría ejecutar todo lo necesario antes de ya estar consumiendo el primer mes de Air VPN"
- L2 (operator choice): `prep_movies` — declarative prep only; Sonarr, TV provider admission, live indexer/API wiring, secret material and the purchase itself stay out of scope.
- L3 (evidence at lane opening): main already carries `pf-update.py`, the 1637/UDP CNP lane, `airvpn-reissue.sh`, `airvpn-hummingbird-check.md` and the full post-purchase runbook. The gluetun contract entry is not in `contracts/contract.yaml`; `47107` is documented but not in the qBit CNP; qBit remains `replicas: 0`. Prowlarr/Radarr registration is live UI/API work, not Helm.
- L4 (T2 RED, 2026-11-20): `scripts/airvpn-reissue.sh --self-test` passed 8/8, but `bash tests/scripts/test-pf-update.sh` failed 5/5 with `SCRIPT` exit 2 and empty mock log. Root cause: `tests/scripts/test-pf-update.sh:24` still points at `apps/qbittorrent/base/pf-update.py`, absent after the namespace migration; the real script is `apps/media/qbittorrent/base/pf-update.py`. The test never executed the sidecar, so this is a dead proof on main, not a behavior regression. T2b opened; no test weakened.
- L5 (T1/T2/T2b GREEN, 2026-11-20): contract dry-run exit 0, only the four `human-ceremony` properties, anchor `# --- grafana ---` at line 128, `INFO contract-apply: dry-run … nothing written`. `tests/scripts/test-pf-update.sh:2,24` repointed to `apps/media/qbittorrent/base/pf-update.py` (comment + `SCRIPT=`); same assertions, RED 5/5 → GREEN 5/5 (`ALL CASES PASSED`, exit 0). `scripts/airvpn-reissue.sh --self-test` 8/8 in both runs (exit 0). No secret material, no CNP, no replica change.
- L6 (T4 closeout, 2026-11-20): `git diff --check` exit 0; `check-doc-links` exit 1 with 6 findings, none on a file touched by this lane (pre-existing); `validate-kustomize` PASS 271 / FAIL 0 / SKIP 4; `validate-kubeconform` PASS 271 overlays, 2330 valid / 0 invalid / 0 errors / 213 skipped; `check-base-integrity --base forgejo/main --all` PASS (ancestry + tree-drift, 2 ahead / 0 behind at check time, before the T3 commit); `check-odd-plan` PASS 1/0 after the `Lane: L2-L3 local` header fix; `check-vocabulary` 0 forbidden-alias hits / 0 NEW. Slice boundary: 3 commits ahead of `forgejo/main`, all authored lines in this lane are documentation/test-path only. No push, PR, merge, live cluster access, purchase or secret material.
