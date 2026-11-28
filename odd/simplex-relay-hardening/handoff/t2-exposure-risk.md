# Handoff envelope — T2 — public-exposure risk audit (delegated)

Evidence commit: `c05366cf8`. Lane: `odd/tasks/simplex-relay-hardening.md`.

Handed to one writer with `Spec: odd/tasks/simplex-relay-hardening.md, T2, S1/S5/S6` and the single
allowed surface `docs/research/simplex-relay-public-exposure-risk.md`.

Evidence returned: the access path is CGNAT, so publication needs a second public host whose 443 is
already the tailnet control plane's; admission control is the single shared queue password with no
per-friend revocation; the address is bound to the certificate, so temporary publication is not
available; and the `smp` start banner ships that password to VictoriaLogs. Declared unknown rather than
assumed: whether headscale v0.29.4 grants accept an IP/CIDR in `dst`.
