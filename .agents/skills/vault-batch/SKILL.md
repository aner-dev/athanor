---
name: vault-batch
description: >
  Trigger: any agent task that reads OpenBao (BAO_TOKEN, bao read, host:seed,
  gh:agent, gt:agent, token ceremony, secret rotation). Batch all vault reads
  into ONE shell call with ONE secret-tool lookup so KeePassXC prompts once
  per task instead of once per command. Fresh agent processes never inherit
  exports — plan the batch, don't assume it.
license: Apache-2.0
metadata:
  author: aner
  version: "0.1.0"
  status: experimental
  tags: "openbao,bao,vault,keepassxc,secret-tool,pop-up,agents"
  adr: ""
---

# Vault Batch

One KeePassXC approval per task, not per command. Every agent tool call is a
fresh process: `export` dies with it, and every `secret-tool lookup` opens a
new D-Bus connection that prompts again (upstream KeePassXC authorizes per
connection — "Allow always" does not persist, `keepassxreboot/keepassxc#7464`).
So the cost unit is the **call that touches the vault**, never the command.

## The rule

**At most ONE vault unlock per agent tool call, and the lookup lives inside
`mise run bao:auth` — never inline.** Everything that needs vault material in
that task goes inside the same `bash -c`, chained with `&&`. Commands that need
no secrets (`rg`, `git log`, `shellcheck`, file reads) cost zero pop-ups and go
in their own calls.

Reaching the vault is not part of that cost: the default is the declarative
route (ADR-118), so no port-forward. Keep the export: bare `bao` outside mise
keeps its compiled loopback default and still needs it; `mise run` lines ride
the `[env]` route default and ignore it (harmless). Break-glass (route down):
forward up + direct script with `BAO_ADDR=http://127.0.0.1:8200` — `mise run`
always applies `[env]` over exports, so only direct scripts honor the override.

## Pattern (copy it — cache first, batch second)

Default: the 6h session child means zero pop-ups. Mint it once per day
in one authorized shell, then every later call adopts it with no dialog:

```sh
eval "$(mise run bao:auth)"      # the one pop-up (session cache first, root only if none live)
mise run cluster:bao-session     # mint the 6h read-only child, cached 0600
mise run gh:agent -- api user    # from here on: no pop-up, harness adopts the child
mise run gt:agent -- auth status # same child, same zero pop-ups
```

Only when no live child exists (fresh machine, expired cache) batch into
ONE call with ONE unlock — one prompt for the whole task, never one per
command. The lookup stays inside `mise run bao:auth`: an agent never writes
`secret-tool lookup` in a command, because each inline lookup is a new D-Bus
connection and a new KeePassXC Allow.

```sh
bash -c '
_prev_bao_addr="${BAO_ADDR:-__unset__}"
export BAO_ADDR=https://bao.athanor.local        # bare bao needs it (own loopback default); mise-run lines ignore it and ride the [env] route default (ADR-118)
eval "$(mise run bao:auth)"                      # cache-first: root pop-up only when no 6h child is live; BAO_TOKEN scoped to this shell
bao read -format=json secret/data/host/agent/gh | jq -r ".data.data | keys"   # names only, via route
mise run gh:agent -- issue view 123 --json url                                # route default, resolves its own token, no extra prompt
if [ "${_prev_bao_addr}" = "__unset__" ]; then unset BAO_ADDR; else export BAO_ADDR="${_prev_bao_addr}"; fi
unset _prev_bao_addr BAO_TOKEN VAULT_TOKEN; echo CLEANED'
```

Notes that matter:

- `eval "$(mise run bao:auth)"` works in non-interactive shells (raw stdout
  since `fix/mise` #333) — one lookup inside the wrapper, same cost for the
  batch. Use it for both pure `mise run` batches and raw `bao read`/`curl`
  calls; never replace it with an inline lookup.
- Credential order is keyfile-only machine DB first (`keepassxc-cli show -s`,
  no D-Bus, no access prompt), then `secret-tool lookup` while that DB is
  unprovisioned — so today's pop-up means the machine DB is missing, not that
  batching failed (sysadmin ADR-015).
- Full `keepassxc-cli` command reference (hands-on verified, dummy data only): sysadmin `upstream:skills/keepassxc-cli/SKILL.md` — invocation shape, verified table, value-move ceremony.
- Never `export BAO_TOKEN` expecting it to survive to your next tool call.
  It won't. Each call starts unset.
- Values live in shell vars and die with `unset` in the same call. Never
  `echo`/`printf` a value, never put one in argv (`-H "Token $T"` via var
  is fine — the var never prints), never paste one into chat/transcripts.
- Read-only first: `keys` listings, `.../verify` endpoints, `GET` lists.
  Writes (seed/rotate/create/revoke) need explicit human authorization per
  operation class — batching is not authorization.
- One lookup failing (timeout, no prompt answered) aborts the whole batch:
  report it once, do not retry in a loop (every retry is another pop-up).

## Anti-patterns (each costs pop-ups or leaks)

- N tool calls each starting with their own lookup → N prompts. Regroup.
- Piping the unlock eval (`eval "$(mise run bao:auth)" | tail`) → the export
  dies in the pipeline subshell and the next command sees `BAO_TOKEN` unset,
  which reads exactly like a harness/D-Bus defect. Run the eval bare in the
  same call that consumes it (measured 2026-11-28).
- `mise run bao:auth` bare on a terminal and copying the output → the root
  token lands in a transcript = rotation event. `eval` it or don't run it.
- `bao kv get -mount=secret <full-api-path>` → 403 preflight on CLI ≥2.7.1.
  Use `bao read -format=json <full-api-path>` (direct GET, same `.data.data`).
- Assuming the DB unlock lasts: unlock idle-timeout only skips the *unlock*
  prompt, never the per-connection *access* prompt. Zero-prompt operation
  needs `keepassxc-cli`+keyfile or `ConfirmAccessItem=false` on a
  machine-only group — both live in `~/sysadmin`; machine-DB path per
  sysadmin ADR-015 (the `keepassxc-zero-prompts.md` research note never landed on disk).
