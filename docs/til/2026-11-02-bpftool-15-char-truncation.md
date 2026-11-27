# bpftool truncates program/map names to 15 chars — correlate by ID

## Context

Triage output from `bpftool prog show` / `bpftool map show` / `bpftool
net show` lists Cilium programs with names that look suspiciously
similar (`cilium_...` prefixes cut mid-word).

## Surprise

The kernel `comm`-style name field is 16 bytes including the NUL, so
`bpftool` shows at most 15 characters. Two different programs
(`cilium_lxc_ingress` vs `cilium_lxc_egress...`, TCX attach variants,
per-endpoint clones) can render IDENTICALLY. Grepping the name column
to prove "the program is / is not attached" matches the wrong row as
often as the right one.

## What to do next time

- Correlate by numeric ID (`bpftool prog show id <N>`,
  `bpftool net show`'s numeric prog ids), never by the truncated name.
- When pasting evidence, include the ID column — a name-only paste is
  not disambiguating and will mislead the next reader.

## Related

- `.agents/skills/gateway-upstream-triage/SKILL.md` — step 8.
