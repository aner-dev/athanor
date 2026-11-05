# Host-level datapath state: sources live here, installation stays human

These units are the persistence form for host-level datapath state that GitOps
does not and cannot own (ADR-110). The sources are versioned here so they cannot
rot on the node; **installing them is the operator's step**, exactly like the
`doas` wrapper that lives in `/usr/local/sbin`.

| File | Installed to |
|---|---|
| `cilium-pre-mangle-guard.service` | `/etc/systemd/system/` |
| `cilium-pre-mangle-guard.timer` | `/etc/systemd/system/` |
| `../cilium-pre-mangle-guard.sh` | `/usr/local/sbin/cilium-pre-mangle-guard` (root:root 0755) |

Install (root; adjust the repo path to your worktree):

```sh
install -o root -g root -m 0755 scripts/cilium-pre-mangle-guard.sh /usr/local/sbin/cilium-pre-mangle-guard
install -o root -g root -m 0644 scripts/systemd/cilium-pre-mangle-guard.service /etc/systemd/system/
install -o root -g root -m 0644 scripts/systemd/cilium-pre-mangle-guard.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now cilium-pre-mangle-guard.timer
```

Optional ntfy (the alert is a single line in the journal when this file is
absent — never silent, but not push):

```sh
printf '%s\n' 'NTFY_URL=https://ntfy.athanor.local/<topic>' > /etc/cilium-pre-mangle-guard.env
chmod 0600 /etc/cilium-pre-mangle-guard.env
```

Verify:

```sh
/usr/local/sbin/cilium-pre-mangle-guard status        # PRESENT+FIRST
systemctl list-timers cilium-pre-mangle-guard.timer   # NEXT in <60s
journalctl -u cilium-pre-mangle-guard -n 20           # ok: ... every minute
```

Validate the loop (deliberately breaks the guard; it must come back on its own
within one minute — the whole point of a reconciler):

```sh
/usr/local/sbin/cilium-pre-mangle-guard remove && /usr/local/sbin/cilium-pre-mangle-guard status  # ABSENT, exit 1
curl -k -s -o /dev/null -w '%{http_code}\n' --max-time 12 https://forgejo.athanor.local/          # 503 proves the guard is load-bearing
sleep 70; /usr/local/sbin/cilium-pre-mangle-guard status                                         # PRESENT+FIRST again
```

Removal condition (ADR-110): delete the units, the script and the tracker entry
when Cilium stops clobbering the mark (verified with the `IP_TRANSPARENT`
reproduction leaving `in_martian_src` flat) or when Cilium drops iptables
entirely (the script then exits 20 and reports the chain is gone).

## Why a timer and not the `local.d` boot hook

The `local.d` hook (used by `cilium-proxy-return-rule.sh`) replays an event: the
boot. This state lives **inside a chain Cilium rebuilds**, so it is lost at
moments that have nothing to do with booting — an agent restart is enough. A
hook would be green at every boot and still leave the Gateway down after the
first image bump. A converging timer watches the condition, not the event.
