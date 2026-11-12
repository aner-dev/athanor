# AirVPN WireGuard check — workstation-only (Hummingbird)

Proves, **before anything reaches the cluster**, that the WireGuard keypair,
the assigned `Address` and the `${SERVER}:1637` endpoint AirVPN serves are
valid and usable. It runs on the workstation, inside a throwaway network
namespace, and it never lands material in this repository.

Why it exists: the purchase slice seeds OpenBao and then wires gluetun, and a
bad keypair only shows up as a silent crash-loop in the cluster where the
signal is expensive to read. A five-minute workstation check moves that
failure to where the error message is legible.

Explicitly **not** in scope: no cluster access, no CNP, no ESO, no converge.
Those belong to the purchase slice in `odd/tasks/airvpn-prep.md`.

## What this check can and cannot prove

| Claim | Proven here? | Where it is actually proven |
|---|---|---|
| The keypair + `Address` are accepted by AirVPN | Yes — WireGuard handshake | this guide, step 4 |
| Hummingbird serves UDP 1637 for this account | Yes — handshake completes | this guide, step 4 |
| The 5 static ports are reserved on the account | **No** | AirVPN Client Area → `/ports/` (no API exists) |
| gluetun converges inside the cluster | No | purchase slice (`mise run contract:ceremony` → ESO `Ready`) |
| The forwarded port reaches qBittorrent | No | purchase slice pf-update sidecar |
| Keys are fresh | **No** — re-issuing does not rotate | `/apisettings/` rotation is a UI act |

## 1. Preconditions

- An active AirVPN plan on the account you will actually use. A lapsed plan
  loses the port reservation (see §6) and the handshake will fail here too.
- `wireguard-tools` and `doas` on the workstation; `/dev/net/tun` present
  (`ls /dev/net/tun`).
- The API key from AirVPN → Client Area → **API** (`/apisettings/`). Mint it
  there; it is per-account and can be revoked from the same page.

Load the key into one shell, never into a command line and never into
`~/.zshrc` (zsh-safe: `read -s` takes the prompt as `VAR?prompt`):

```zsh
read -s "AIRVPN_API_KEY?AirVPN API key: "
export AIRVPN_API_KEY
```

The pop-up-style prompt keeps the value out of `history` and out of `ps`. Close
that shell when the check is done.

## 2. Generate the `.conf` on the workstation

```zsh
mkdir -p "$HOME/airvpn"
bash scripts/airvpn-reissue.sh --server Hummingbird --port 1637 --output "$HOME/airvpn/wg0.conf"
```

The script prints the endpoint, the *first octet* of the assigned address, the
file size and a sha256 fingerprint — never a key. It refuses an output path
inside the repository, writes the file `600`, and keeps a previous profile as
`wg0.conf.bak` when you pass `--force`.

If it answers `no entry IP on Hummingbird serves UDP 1637`, the server name or
the port is wrong: confirm the exact server name in the Client Area server list
before buying anything else. Verified WireGuard ports are **1637** and
**47107**; 51820 and the OpenVPN-style ports answer `zero files in package`.

## 3. Shape checks — no values printed

```zsh
stat -c '%a %s %n' "$HOME/airvpn/wg0.conf"
rg -n -c '^\[Interface\]' "$HOME/airvpn/wg0.conf"
rg -n -c '^\[Peer\]' "$HOME/airvpn/wg0.conf"
rg -n '^Endpoint = ' "$HOME/airvpn/wg0.conf"
rg -n -c '^(PrivateKey|PresharedKey|Address|PublicKey|AllowedIPs) = ' "$HOME/airvpn/wg0.conf"
```

Expected: mode `600`; one `[Interface]`; one `[Peer]`; one `Endpoint` whose
port is `1637`; five key lines present. The `Endpoint` is the only value this
prints, and it is public server data — every other line stays unread.

If `Endpoint` points at a host you do not recognise as Hummingbird, stop: the
generator answered for a different server than the one you asked for.

## 4. Prove the tunnel in a throwaway namespace

The namespace is the point: the handshake is proven without routing the
workstation's traffic, and the check is undone by deleting one namespace.

Drop the `DNS` line first — `wg-quick` would otherwise rewrite the
**workstation's** resolver, which is not a side effect this check is allowed to
have. The file is named `avcheck.conf` on purpose: `wg-quick` takes the
interface name from the filename, and `airvpn-check` would be 12 characters
plus a `wg0-` prefix — past the 15-character interface limit:

```zsh
rg -v '^DNS' "$HOME/airvpn/wg0.conf" > /tmp/avcheck.conf
chmod 600 /tmp/avcheck.conf
doas ip netns add airvpn-check
doas ip netns exec airvpn-check wg-quick up /tmp/avcheck.conf
```

Wait a few seconds, then read the handshake state:

```zsh
doas ip netns exec airvpn-check wg show
doas ip netns exec airvpn-check ip route get 1.1.1.1
```

`wg show` masks the preshared key as `(hidden)`; nothing else it prints is
secret. Pass conditions:

- `latest handshake` is a non-zero age (seconds to a minute), and
- `transfer: … received` is non-zero — this is the provider accepting your
  keypair and address, and
- `ip route get 1.1.1.1` reports `dev wg0`.

A tunnel that carries packets up but receives zero is a rejected keypair, an
expired plan, or a blocked UDP 1637 on the workstation's network — not a
gluetun problem, and not something the cluster can fix.

Tear down always, in this order:

```zsh
doas ip netns exec airvpn-check wg-quick down /tmp/avcheck.conf
doas ip netns del airvpn-check
rm -f /tmp/avcheck.conf
```

`ip netns del` tears the interface down even if `wg-quick down` failed, so a
half-broken check never leaves a namespace behind. Confirm with
`doas ip netns list` — expected: no `airvpn-check` line.

## 5. Confirm the forwarded port is actually reserved

No API can answer this: AirVPN manages port forwarding **only** through the
Client Area. Open `/ports/` and confirm the account holds the static port
qBittorrent will be told to listen on. Record the number next to nothing else —
it is an address, not a credential, and it is one of the four properties of the
`k8s/qbittorrent/gluetun` payload.

What the cluster consumes is that one number as `VPN_PORT`; the pf-update
sidecar POSTs it to qBittorrent, which is a different mechanism than gluetun's
native port-forward for PIA/Proton/PrivateVPN and does not exist for AirVPN.

## 6. Monthly rhythm and the consequence of a lapse

Re-issue around **day 25** of a billing month **only when the box is earning
its keep**: download queue above ~30% of the plan's traffic budget, or
private-tracker ratios below 0.5. An idle month does not earn the ritual — the
re-issue returns the same profile, so the traffic is the only thing it costs.

- Re-issuing does **not** rotate keys. Rotation is a UI act on `/apisettings/`
  that invalidates the old keypair and forces a re-download; after rotating,
  re-run this guide and then `mise run contract:ceremony` to replace the three
  WireGuard properties in OpenBao.
- **Lapse consequence:** the static port reservation is bound to the plan being
  valid. When it lapses, the reservation is lost — the port is somebody else's,
  and a re-purchase does not necessarily hand the same one back. Recovery is a
  Client Area `/ports/` reservation plus a fresh converge, and qBittorrent must
  be repointed at the new number. That is the cost of skipping this rhythm.

## 7. Handoff into the cluster (purchase slice only)

The `.conf` values are material; the cluster reads them from OpenBao, never
from this file:

1. Stage the four values — three from `wg0.conf` plus the reserved port — and
   run `mise run contract:ceremony` against the proposal for
   `k8s/qbittorrent/gluetun` (`odd/tasks/airvpn-prep.md` T4).
2. Verify ESO `Ready` and that gluetun logs a handshake.
3. Keep `$HOME/airvpn/wg0.conf` on the workstation, `600`, as the reference for
   the next re-issue. It is never committed, never mounted, never copied into
   the tree.

## 8. Failure fingerprints

| Output | Meaning | Next move |
|---|---|---|
| `zero files in package` | that entry IP/server does not serve the requested UDP port | script retries entries 1/3/2/4; try `--port 47107` |
| `Not authorized` | API key revoked or rotated | mint a new key at `/apisettings/` |
| `wg show` handshake never appears | keypair rejected, plan expired, or UDP 1637 blocked upstream | check plan state in Client Area, then the local network |
| handshake fine, `received` stays 0 | the provider accepted the handshake but drops the peer | re-issue; if it persists, the account, not the config, is the problem — AirVPN support |
| `refusing to write inside the repository` | output path resolved inside the worktree | write to `$HOME/airvpn/` |

## Related

- `scripts/airvpn-reissue.sh` — the generator (`--self-test` runs offline).
- `odd/tasks/airvpn-prep.md` — the pre-purchase slice and its purchase entry criteria.
- `.agents/skills/torrent-plane/SKILL.md` — the kill-switch plane this key feeds.
- `docs/conventions/external-secrets-contract.md` — the shape the payload must satisfy.
