# AirVPN activation runbook — from purchase to the first safe movie import

This is the single entry point for the **post-purchase** AirVPN activation. It sequences work that is already decided elsewhere; it does not redefine the architecture. Give an agent this file plus the current step, and it should be able to act without a context dump.

**Outcome**: a paid AirVPN tunnel lives in gluetun, qBittorrent transfers only through that tunnel, Prowlarr has tested public indexers, and Radarr imports a small movie slice through hardlinks. **Series/Sonarr is a separate follow-up.**

## Quick path

1. Buy **one month** of AirVPN after a fresh price/source check. Never annual upfront.
2. Bind the static forwarding port in the AirVPN Client Area; the API does not do this.
3. Re-issue the WireGuard `.conf` outside the repo and verify it with the Hummingbird workstation check.
4. Seed the gluetun credential contract with a human ceremony; converge and audit. Names only in git.
5. Flip qBittorrent `replicas: 0 → 1` **in the same diff** that lands provider credentials.
6. Verify tunnel, kill-switch, qBit WebUI and forwarded port before adding any indexer.
7. Add and test the four admitted public indexers in Prowlarr.
8. Wire qBit into Radarr, import five movies, and prove hardlinks.
9. Record evidence in the linked ODD trackers. Stop; do not scale to bulk downloads.

If any verification in steps 3, 4, 6, 7 or 8 fails, **stop**. Do not “temporarily” disable the kill-switch or widen egress.

## Ownership and boundaries

| Role | Does | Does not |
|---|---|---|
| Operator | Buys the plan, binds the port, supplies API/credential values through the approved ceremony, uses the browser UI where no wrapper exists | Puts values in chat, git, manifests or tickets |
| Agent | Sequences steps, runs read-only verification, prepares diffs, runs offline tests, records evidence | Reads key material, touches the live cluster from a second worktree, invents secrets or skips gates |
| Cluster | Reconciles GitOps changes only through `forgejo/main` | Receives manual patches that drift from git |

The live cluster is post-merge single-writer. Do not run this runbook from a second worktree against live state.

## Pre-purchase readiness (executed 2026-11-20)

Done **before** spending the first AirVPN month. None of it needs an account, keys, a port reservation or cluster access; none of it changes the activation gates below.

| Item | State | Evidence |
|---|---|---|
| gluetun credential contract | Shape dry-run PASS, **not applied** | `mise run contract:apply -- --proposal /tmp/airvpn-gluetun-secrets.yaml --dry-run` exit 0; four `human-ceremony` properties; anchor `# --- grafana ---` at `contracts/contract.yaml:128`. The operator still approves and applies the diff, then converges. |
| `pf-update` proof | GREEN 5/5 | `bash tests/scripts/test-pf-update.sh`; its `SCRIPT=` path was repointed to the post-namespace-migration location. |
| Reissue ritual | GREEN 8/8 | `scripts/airvpn-reissue.sh --self-test`. |
| qBit state | `replicas: 0` deliberately unchanged | `apps/media/qbittorrent/base/helm-release.yaml`; no provider env landed. |
| Network / cluster | Untouched | No CNP change, no `47107` lane added, no live kubectl, no kill-switch test. |
| Series | Out of scope | No Sonarr, no TV `coverage-gap` admitted; this runbook stays movies-only. |

Still impossible before purchase: account/API key/`.conf`, Client Area `/ports/` reservation and `VPN_PORT`, real OpenBao seed + converge, Hummingbird handshake, the replica flip, forwarded-port proof, and Prowlarr/Radarr live registration.

SSOT: [odd/tasks/airvpn-prepurchase-prep.md](../../odd/tasks/airvpn-prepurchase-prep.md).

## Preconditions

- [ ] AirVPN is the selected provider; the account exists and is paid for **one month**.
- [ ] A fresh source check of current price and WireGuard facts was done immediately before purchase.
- [ ] You know the static forwarding port assigned in the Client Area. WireGuard entry ports (`1637`/`47107`) are **not** the same thing as the forwarded client port.
- [ ] The operator can perform a host credential ceremony and a contract apply without pasting values.
- [ ] `forgejo/main` is current and the execution worktree is clean.
- [ ] No private tracker account is involved yet. Current indexer set is public-only.

## Step 1 — Purchase and account facts

1. Re-check the provider price and current WireGuard endpoint facts from primary sources.
2. Buy **one month only**. Record the decision and amount in the owning feature doc if spend occurs.
3. Confirm in the Client Area:
   - WireGuard service available;
   - static port assigned;
   - the port reservation is active for the paid period.

**Gate**: no active account + assigned port → stop. Do not flip qBittorrent replicas.

## Step 2 — Bind the static port

AirVPN has no port-binding API. Bind the forwarded port manually in the Client Area `/ports/` page. Never automate this with an invented endpoint.

**Gate**: if the port cannot be bound, stop. `pf-update` cannot substitute for a missing provider-side reservation.

SSOT: [`airvpn-prep.md`](../../odd/tasks/airvpn-prep.md).

## Step 3 — Re-issue and verify the WireGuard config

Use the house script; it keeps the API key out of argv and refuses paths inside the repo:

```sh
AIRVPN_API_KEY=<operator-supplied> scripts/airvpn-reissue.sh --output /tmp/airvpn-wg0.conf --server <server-id>
```

Then run the workstation-only check in [`airvpn-hummingbird-check.md`](airvpn-hummingbird-check.md). The pass condition is a non-zero handshake and non-zero received bytes, with the route through the WireGuard device.

**Gate**: no handshake or no bytes → stop. Do not paste the `.conf` or key into any repo file.

## Step 4 — Seed credentials

Follow `secret-contract-proposal` / `bao-operator`:

1. Regenerate or reuse the proposal shape from `airvpn-prep.md` for `k8s/qbittorrent/gluetun`.
2. Run `contract:apply --dry-run`; the operator approves the diff.
3. Apply, converge with the authorized ceremony, validate and audit.
4. Confirm names only: `WIREGUARD_PRIVATE_KEY`, `WIREGUARD_PRESHARED_KEY`, `WIREGUARD_ADDRESSES`, `VPN_PORT`.

**Gate**: `bao:audit` must be green. No value may appear in stdout, stderr, git or this runbook.

## Step 5 — Activate qBittorrent

Open a feature slice from verified `forgejo/main`. In the **same diff**:

- flip `apps/media/qbittorrent/base/helm-release.yaml` `replicas: 0 → 1`;
- land the provider env/ESO wiring that Step 4 made possible;
- keep gluetun's blocking firewall and `NET_ADMIN` container-scoped exception intact.

Run L2/L3, base integrity and a disposable validation leg when the diff touches CNP/network shape. Push and PR; merge remains a separate operator token.

SSOT: [`qbittorrent-post-vpn.md`](../../odd/tasks/qbittorrent-post-vpn.md), [`torrent-plane` doctrine](../../AGENTS.md).

**Gate**: do not activate with placeholder VPN env. A provider-less gluetun falls back to PIA and CrashLoops; that is not a runnable state.

## Step 6 — Prove the tunnel before touching trackers

Verify, in order:

- [ ] gluetun reports a healthy WireGuard session with the chosen provider endpoint.
- [ ] qBit WebUI is reachable through `qui` / internal route.
- [ ] The forwarded port reaches qBit through `pf-update` (`/tmp/gluetun/forwarded_port` handoff shape).
- [ ] With the tunnel forced down, qBit has **no** non-cluster egress. This is the kill-switch proof.
- [ ] With the tunnel up, egress still goes through gluetun only.

**Gate**: any red row → stop. Never disable `VPN_PORT_FORWARDING` or open a `toEntities: [world]` lane to “fix” this.

## Step 7 — Prowlarr indexers

Add and test exactly the admitted public set:

| Indexer | Use |
|---|---|
| Nyaa | Anime, mapped as TV/Anime or Movies/Other |
| YTS | Movies only, smallest footprint |
| LimeTorrents | Movies and some TV/Anime |
| AnimeTosho | Anime auxiliary |

Verify that each test query reaches its enumerated FQDNs. EZTV, 1337x and TPB remain out until a named `coverage-gap` passes the five gates in [`torrent-provider-criteria.md`](torrent-provider-criteria.md).

**Gate**: if Prowlarr cannot fetch definitions or test an indexer, stop. Do not widen CNP egress by hand; diagnose the egress incident first.

## Step 8 — Radarr movie slice

1. Configure qBit in Radarr as the download client. Prowlarr does **not** sync download clients.
2. Set category, root folder `media/movies`, naming and the chosen quality profile from [`arr-stack-standards.md`](arr-stack-standards.md).
3. Add **five movies**, not the whole library.
4. Verify:
   - [ ] torrent completes through gluetun;
   - [ ] Radarr import uses a hardlink, not a copy (`same device + matching inode`);
   - [ ] Jellyfin sees the imported movie through its RO `movies` subPath;
   - [ ] `PurgeMissing` stays `never` while writers move files.

**Gate**: no hardlink proof → stop. A copy leaves the seed orphaned without an error.

SSOT: [`radarr-library-procedure.md`](radarr-library-procedure.md), [`arr-stack-topology.md`](arr-stack-topology.md).

## Step 9 — Record and stop

Append to the owning ODD logs:

- purchase date and one-month boundary;
- port bound and tunnel verification evidence;
- indexers added/tested;
- the five-movie slice result and hardlink proof;
- anything intentionally not done.

Do **not** scale to bulk downloads in the same session. Do not start series/Sonarr from this runbook.

## Explicit non-goals

- No Sonarr, no TV indexer admission and no “series pipeline” claim.
- No private trackers: Prowlarr browses from the home IP while qBit announces through the VPN; that mismatch needs its own IP-coherence decision.
- No annual VPN purchase, no invite buying, no seedbox.
- No comics, books, music or games activation.
- No kill-switch bypass, no `world` egress, no secrets in git or chat.
- No live mutation from a non-owner worktree.

## Operator handoff prompt

After purchase, give the agent exactly this:

```text
Leé docs/guides/airvpn-activation-runbook.md y ejecutá desde el step actual. No saltes gates, no imprimas secretos, no toques el cluster live desde otro worktree, y pará en el primer gate rojo.
```

## SSOT index

| Topic | Source |
|---|---|
| Pre-purchase infra, port facts, contract shape | [`odd/tasks/airvpn-prep.md`](../../odd/tasks/airvpn-prep.md) |
| Post-purchase freeze and cutover caveats | [`odd/tasks/qbittorrent-post-vpn.md`](../../odd/tasks/qbittorrent-post-vpn.md) |
| Workstation WireGuard check | [`airvpn-hummingbird-check.md`](airvpn-hummingbird-check.md) |
| Provider admission gates | [`torrent-provider-criteria.md`](torrent-provider-criteria.md) |
| Arr-stack invariants and hardlinks | [`arr-stack-standards.md`](arr-stack-standards.md) |
| Paths and mount contract | [`arr-stack-topology.md`](arr-stack-topology.md) |
| Radarr procedure | [`radarr-library-procedure.md`](radarr-library-procedure.md) |

## Verification profile

- Docs-only: no cluster objects, no new CNP, no secret material.
- Checks: ODD shape, doc links, `git diff --check`, base integrity, signed commits.
- This runbook does **not** prove the VPN works; that is what its gates are for when executed post-purchase.
