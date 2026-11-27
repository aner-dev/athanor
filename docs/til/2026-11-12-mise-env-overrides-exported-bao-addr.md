# TIL: `mise [env]` silently beats your `export` — verify with `mise env`

Date: 2026-11-12. Cost of learning: one failed `pr create`, one confused
"LABEL-GAP", and a week of route-first messaging that never reached
`mise run` tasks.

## The surprise

`mise.toml [env]` **overrides** inherited process environment — it does not
fill gaps. Proof by effect:

```sh
export BAO_ADDR=https://probe.invalid
mise env | rg BAO_ADDR
# export BAO_ADDR='http://127.0.0.1:8200'   ← your export is gone
```

So `export BAO_ADDR=https://bao.athanor.local` in front of
`mise run gt:agent ...` is a no-op: the task dials whatever `[env]` says.
The failure blamed the vault ("cannot read ... check BAO_ADDR") while
echoing the loopback default — the export had been discarded two layers
below the error message.

## The rule

1. **Never steer a `mise run` task with an export.** If the value lives in
   `[env]`, the file wins. Period.
2. **Bare `bao` outside mise is the mirror case:** it keeps its compiled
   loopback default, so there the one-line export is still required.
2. **Prove the environment, not the command line:** `mise env | rg KEY`
   shows what the task will actually see. `echo $KEY` shows what you *wish*
   it saw. The first one is the measurement.
3. **Direct scripts honor the environment; `mise run` applies `[env]`.**
   Break-glass pattern: forward up + call `scripts/*.sh` directly with the
   env var set (proven 2026-11-12: `BAO_ADDR=loopback scripts/gt-forgejo.sh
   label list` with token env → labels OK while `mise run gt:agent` died).
4. **Error attribution:** a `BAO_ADDR=(loopback)` in a mise-task error after
   you exported the route is not a vault outage — it is this override. Check
   `mise env` before you check the network.

## Why it hid so well

Every layer looked correct in isolation: the export was set (shell), the
header documented it (task file), the route answered (network), the token
was valid (vault). The clobber happens in the one layer nobody re-read:
mise's env resolution between your shell and the task process. Four green
layers + one silent rewrite = one fully misleading error.
