# Tailnet node naming convention

Scope: node **hostnames** in the tailnet served by headscale (`vpn.athanor.fyi`).
Owner: the mobile/device lane. Applies to the control plane's node list, not to DNS
records and not to Kubernetes object names.

Reference only: this borrows the *shape* of `docs/conventions/file-naming.md`
(kebab-case, role-first, closed vocabulary) and `docs/conventions/branch-worktree-naming.md`
(a fixed type token before a free slug). It deliberately does **not** adopt the
Kind-to-Kebab mapping, because a tailnet node is not a Kubernetes kind and forcing the
parallel produces names nobody can read.

## 1. Why this exists

A node name is load-bearing in three places at once: `headscale nodes list`, the
client's `tailscale status`, and every ACL/grant that names a destination. When a host
carries **two** identities (a tagged infrastructure node and an untagged receiver on the
same box) the failure mode is not a broken configuration — it is an operator reading
`100.64.0.x` and guessing wrong. The name has to answer "what duty does this node serve"
without opening a manifest.

Current state, measured 2026-11-26 (`headscale nodes list`):

| Hostname | Address | Tags | Duty |
| -------- | ------- | ---- | ---- |
| `athanor-node-01` | `100.64.0.2` | `tag:exit`, `tag:router` | k3s host, exit node, subnet router |
| `honor-x6a-plus-1` | `100.64.0.3` | none (user `anerleon`) | the phone |
| `honor-x6a-plus` | `100.64.0.4` | none | superseded enrollment, offline |
| `workstation-test` | `100.64.0.1` | none | stale, offline |

## 2. The two shapes

**Infrastructure nodes** (owned by the cluster or the access plane):

```
<site>-<role>-<NN>        athanor-node-01   athanor-edge-01   athanor-inbox-01
```

**Personal devices** (owned by a human, enrolled by a human):

```
<vendor>-<model>[-<N>]    honor-x6a-plus    honor-x6a-plus-2
```

## 3. Rules

1. **`<site>` is fixed** for infrastructure: `athanor`. It never varies per node.
2. **`<role>` comes from a closed vocabulary**, matching the duty the node actually
   performs:
   | Token | Means |
   | ----- | ----- |
   | `node` | the k3s host (may also be exit/router; secondary duties live in tags) |
   | `edge` | a public-facing terminator (the future VPS) |
   | `inbox` | an untagged artifact receiver (Taildrop target) |
   | `router` | a pure subnet router when it is not also the k3s host |
   A token that is not in this table is a typo, not an extension.
3. **`<NN>` is a two-digit enrollment ordinal per role**, starting at `01`, **never reused**
   after a node is deleted. It is a generation counter, not a capacity counter.
4. **A re-enrollment of the same personal device increments its suffix** (`honor-x6a-plus`
   → `honor-x6a-plus-2`). The first enrollment carries **no** suffix; `-1` is not used,
   because headscale appends it on collision and a collision is a signal, not a convention.
5. **Untagged devices carry no role token.** Their identity is the device, not a duty.
   Conversely, a node that holds tags must use an infrastructure shape.
6. **The name reflects the primary duty; secondary duties are tags.** `athanor-node-01`
   being both exit and router is a tag fact, not a name fact — renaming it on every role
   change would break every reference.
7. **Stale nodes are deleted, not renamed.** `headscale nodes rename` is for typo repair
   only; a role change is a new node with a new ordinal, because the node key, the address
   and the tags all change with it. Record the rename or the deletion in the consuming
   lane's log.
8. **Character set and length:** lowercase ASCII `[a-z0-9-]`, no underscores, no dots,
   ≤63 characters. It must survive being a MagicDNS label and a `tailscale ping` argument.
9. **Collisions with cluster DNS are forbidden.** A node name must not equal a service
   label from `docs/conventions/dns-subdomains.md`: `vpn.athanor.fyi` is a *service*, and
   naming a node `vpn` would make "reach vpn" ambiguous between a host and a route.

## 4. Applying it to today's inventory

- `athanor-node-01` — **conforms** (site + role + ordinal; two tags, one primary duty).
- `honor-x6a-plus-1` — **non-conforming**: the `-1` came from a headscale collision, not
  from a re-enrollment. Correct name `honor-x6a-plus`, and the old offline entry
  `honor-x6a-plus` (`100.64.0.4`) deleted so the suffix is free.
- `workstation-test` — **non-conforming** and stale: delete it (`headscale nodes delete`).

Sequence matters: delete the stale entries **first**, then rename, or the rename collides
again and the convention appears to be the problem.

## 5. Verification

```sh
# node list must show: one athanor-<role>-NN per infrastructure duty,
# vendor-model[-N] per personal device, and zero off-vocabulary names
headscale nodes list

# no stale nodes: every row should be `online`, or carry a documented reason
headscale nodes list --output json | jq -r '.[] | [.given_name, .online] | @tsv'
```

A name that cannot be read aloud without opening a manifest does not conform.

## 6. Out of scope

- Spectral/ACL naming (tags, `tagOwners`, grants) — owned by `apps/headscale/base/headscale-server.yaml`.
- Cluster DNS labels — `docs/conventions/dns-subdomains.md`.
- Kubernetes object names — `docs/conventions/file-naming.md`.
