# TIL: `tea` from the workstation needs a ClusterIP wrapper — and the wrapper has three traps

Date: 2026-10-18

## Context

`cilium/cilium#49297` leaves the Gateway's L7 path broken: `https://forgejo.athanor.local`
(`:443`) answers `403 Access denied` from Envoy on every route, while a direct port-forward to
the backend returns `200`. So `tea` has no login that reaches Forgejo from this machine — and
that absence is easy to misread as a broken token.

Measured on this workstation:

```
tea logins list   -> only `codeberg` (https://codeberg.org) and `local` (https://localhost:3000)
                     no `athanor` login; BOTH rows show DEFAULT false
tea pulls list    -> NOTE: no login matched this repository, falling back to login 'codeberg'
tea logins status -> local: token does not have at least one of required scope(s): [read:user]
tea pulls list --login local --repo forgejo_admin/athanor  -> a real row
```

Two traps hide in that output. There is **no default login**, so a bare command does not fail
loudly — it silently falls back to `codeberg`, a *mirror*, and then dies with a confusing
"remote repository required". And `local`'s token is **not** dead: it lists PRs fine, it just
lacks `read:user`, so the identity check fails while repo endpoints keep working.

`scripts/tea-forgejo.sh` is the supported path: it ensures a port-forward to the in-cluster
Forgejo ClusterIP, health-gates on `https://localhost:3000/api/healthz`, injects
`--login local` and `--repo <slug>` only where the resolved leaf subcommand declares them,
and `exec`s `tea`. Because it rides the ClusterIP it survives the revert of the `:9443` bypass
lane.

## Surprise

Three non-obvious traps, each of which cost real debugging time:

1. **`mise` shims shadow `~/.local/bin`.** `tea` is pinned in `mise.toml`, and mise's shim
   directory comes earlier in `PATH` than `~/.local/bin`. A wrapper *named* `tea` placed in
   `~/.local/bin` is therefore dead on arrival: `tea` still resolves to the mise shim and the
   wrapper never runs, with no error anywhere. Name the wrapper something else
   (`tea-forgejo`) or invoke it by path.
2. **`pkill -f 'kubectl port-forward'` kills the calling shell.** `-f` matches the whole
   command line, and the shell that invoked the wrapper has `kubectl port-forward` in its own
   argv — so the cleanup matches and kills its own parent. Track the forward with a
   **pidfile** (`setsid … &` then `echo $! >"$pidfile"`) and `kill` that PID.
3. **`tea` declares `--login`/`--repo` per *leaf* subcommand, and Go's flag parser stops at the
   first positional.** `tea --login local pulls list` does not work; `tea pulls list --login
   local` does. Splicing them in blindly is the trap: `tea runners list` declares neither flag
   (it has no help topic at all), so injecting them fails with `flag provided but not defined:
   -login`; `tea repos` and `tea clone` declare `--login` but **not** `--repo`; and
   `tea actions secrets` (a parent) declares neither while `tea actions secrets list` (its leaf)
   declares both. The injection point therefore has to be chosen by *path depth*, with each flag
   injected only where that leaf declares it. The wrapper probes instead of assuming: the first
   non-flag token is taken as the command, each following token is admitted only if the previous
   token's `COMMANDS:` block lists it, and the flags come from that path's own `-h`.

## What to do next time

- Do not read a `403` as an auth failure. Check whether the *front door* is broken before
  minting or rotating a token, and curl a known-good path (ClusterIP port-forward) as control.
- Never give a CLI wrapper the same name as the command it wraps. Verify with `command -v`
  plus the real `PATH` order — mise/aqua shims sit ahead of `~/.local/bin`.
- Never `pkill -f` a process you started from a script: your own command line matches the
  pattern. pidfile + `kill "$pid"`.
- When injecting flags into a wrapped CLI, confirm where *its* parser accepts them. The *leaf*
  subcommand's `-h` is the authority — not memory of another CLI, and not the parent's help. A
  command with no help topic exposes no flags at all: inject nothing and warn, never guess.
- **Measure a CLI's flags with positional parameters, not an unquoted variable.** This shell is
  zsh, which does not word-split `$c`, so `for c in "pulls list"; do tea $c -h; done` passes a
  single argument `"pulls list"` and tea answers `No help topic`. That table looks like a real
  measurement and is silently wrong.
- A login showing `DEFAULT false` in a multi-login setup is not "the safe default" — it means
  bare commands will silently use whatever login the tool falls back to.

## Related

- `scripts/tea-forgejo.sh` — the wrapper (`~/.local/bin/tea-forgejo` is a PATH shim for it).
- `docs/guides/tea-agent-skills.md` §5 — the access rule and the `:9443` lane tradeoff.
- `docs/guides/gateway-49297-world-workaround.md` — datapath side of the same outage.
- `2026-10-17-forgejo-tls-on-3000-in-cluster-consumers-must-use-https.md` — why `:3000` is HTTPS.
- `2026-10-17-cilium-gateway-tls-passthrough-still-uses-envoy.md` — why the `:9443` lane is L4.
