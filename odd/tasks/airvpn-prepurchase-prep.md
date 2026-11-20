# ODD: AirVPN pre-purchase prep (movies-only)

Status: Active. Date: 2026-11-20. Branch `docs/airvpn-prepurchase-prep` from `forgejo/main@defda7197`.
Lane: docs/values-only — no CNP change, no live cluster, no secret material, no replica flip.
Delivery: single-pr (docs + comment-only manifest); work-unit commits, signed `git commit -S -s`.

## Specs

- **S1** (user verbatim): "podemos o Incluso debemos hacer todas esas operaciones y ejecutarlas antes de comprar la VPN ya que todavía no tengo la BPN comprada y me gustaría ejecutar todo lo necesario antes de ya estar consumiendo el primer mes de Air VPN"
- **S2** (operator selection, verbatim): "Prep movies-only ya" — "Contrato en dry-run, tests offline, docs y manifiestos con qBit en replicas 0. Sin Sonarr ni proveedor TV."
- **S3** (user verbatim, scope inherited from the prior diagnosis): "qBit sigue en replicas: 0; faltan WireGuard keys vía contract/converge, reservar y bindinguear el puerto estático, secrets, egress de swarm en la CNP, wiring de Prowlarr como indexer y de qBit como download client de Radarr. Para series hay un bloqueo extra: no hay Sonarr y no hay torrent-provider de TV general admitido (EZTV/1337x/TPB quedan fuera). Para películas, en cambio, Radarr y el plumbing ya están."

## Tasks

- T1 — S1-S3 — Recreate the gluetun secret-contract proposal under `/tmp` and prove it with `contract:apply --dry-run`; record shape evidence only, never values, never edit `contracts/contract.yaml`. Route: inline. Commit: pending.
- T2 — S1-S2 — Run the offline proofs (`tests/scripts/test-pf-update.sh`, `scripts/airvpn-reissue.sh --self-test`) and record exit codes/counts. Route: inline. Commit: pending.
- T3 — S1-S3 — Add a pre-purchase readiness section to the existing `docs/guides/airvpn-activation-runbook.md` and a cross-reference at the qBit `replicas: 0` hold; no new runbook. Route: inline. Commit: pending.
- T4 — S1-S3 — Closeout: base integrity, doc-link and diff checks, commit evidence per task, terminal tracker state. Route: inline. Commit: pending.

## Log

- L1 (user verbatim): "podemos o Incluso debemos hacer todas esas operaciones y ejecutarlas antes de comprar la VPN ya que todavía no tengo la BPN comprada y me gustaría ejecutar todo lo necesario antes de ya estar consumiendo el primer mes de Air VPN"
- L2 (operator choice): `prep_movies` — declarative prep only; Sonarr, TV provider admission, live indexer/API wiring, secret material and the purchase itself stay out of scope.
- L3 (evidence at lane opening): main already carries `pf-update.py`, the 1637/UDP CNP lane, `airvpn-reissue.sh`, `airvpn-hummingbird-check.md` and the full post-purchase runbook. The gluetun contract entry is not in `contracts/contract.yaml`; `47107` is documented but not in the qBit CNP; qBit remains `replicas: 0`. Prowlarr/Radarr registration is live UI/API work, not Helm.
