# Forgejo Runner Naming Convention

## The Problem: UUID-Named Orphan Registrations

Re-registrations with default settings created entries named after raw UUIDs
(e.g. `31656163-6137-3537-6163-383133353932`), alongside one custom-named
runner (`athanor-runner-01`). The UI filled with indistinguishable offline
entries, and nothing tied a Forgejo registration to its k8s daemon, its
OpenBao credentials, or its intended slot. Debugging a `403` on `Declare`
required manually cross-referencing three systems.

## The Solution: Numbered Slot Names

Every runner daemon owns a stable slot name, identical in the Forgejo
registration and in all ceremony records. (The k8s Deployment name stays
chart-managed; the slot binds Forgejo, OpenBao entry, and docs.)

Pattern: `athanor-runner-NN`

- Lowercase, zero-padded two digits: `athanor-runner-01`, never `runner1` or a raw UUID.
- One slot = one Forgejo registration = one daemon = one UUID/token pair.
  Today both live behind the single OpenBao entry both already use; per-slot
  paths (`secret/k8s/forgejo-runner/runner-NN`) arrive only with the second
  daemon. Sharing one pair across two daemons is forbidden — both fight
  over the same `Declare` identity.
- Re-registering the same slot keeps the same name with a fresh pair.
- A retired slot name is never reassigned to a different purpose (e.g. a GPU
  daemon never inherits a decommissioned CPU slot name).

| Good | Bad | Why |
|---|---|---|
| `athanor-runner-01` | `runner` | Globally unique, sortable, slot-addressable |
| `athanor-runner-02` | `65663439-3566-6131-3037-353235623766` | Human-readable in UI, logs, and alerts |
| `athanor-runner-gpu-01` | `gpu-runner` | Capability is part of the slot identity, not a floating tag |

Specialized daemons extend the pattern with a capability infix:
`athanor-runner-gpu-01`. Job routing stays label-based (`runs-on`), the name
is identity, not routing.

## Scope

Default to Global registration (`/admin/actions/runners`) so every repository
can consume CI. Org- or repo-scoped runners are the exception and carry the
scope in documentation, never in the name.

## Scaling Note

Scale vertically first: raise `capacity` on the existing slot before adding a
slot. A second slot doubles credential ceremonies and host contention on this
single-node cluster. See `docs/conventions/hardware-limits.md` (runner sizing
example) for the numbers.

## Expected State

One slot = one live registration. The steady state is one `idle` row per slot
across the user and admin runner lists, and zero `offline` rows: offline rows
are orphan registrations (usually POST-probes that never connected a daemon)
and get deleted after verifying no daemon uses their pair. Scope default is
Global (see Scope above); a user-scoped row is only correct while a daemon is
actively declaring with it during a migration window.
