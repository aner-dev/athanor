---
name: shell-paste-harness
description: >
  Trigger: pasted multi-line shell block hangs, PS2 continuation prompt
  (∙ or >), heredoc never terminates, <<EOF waits forever, pasted policy
  JSON does not execute, zsh paste misbehaves. Rules for handing
  multi-line commands to the human shell (zsh): heredoc terminator
  discipline, printf single-line alternative, abort and verify steps.
license: Apache-2.0
---

# Shell Paste Harness

Scope: any multi-line shell text the agent hands to the human (zsh).
The agent never pastes into the shell itself; it writes text the human
pastes. A block that works in a file can hang when pasted. This skill
owns the handoff format.

## Diagnosis (what the human sees)

- Secondary prompt (`∙`, `>`, or `❮` in this setup) after Enter =
  the shell is waiting for more input, usually the heredoc terminator.
  The block did NOT run (or ran partially: lines before the heredoc
  already executed, lines after it are still pending).
- `Ctrl-C` aborts the pending heredoc and returns to the primary
  prompt. Nothing after the unclosed `<<EOF` ran — re-issue the whole
  block, not just the tail.

## Root causes (ordered by frequency)

1. **Indented terminator.** zsh only accepts the heredoc word at
   column 0 (`<<-` strips leading TABS only, and pastes carry spaces).
   Chat/terminal rendering often indents `EOF` with the surrounding
   block. Fix: terminator flush-left, or avoid heredocs entirely.
2. **Terminator mismatch.** `<<'EOF'` must close with bare `EOF`
   (no quotes, no trailing spaces, no `\r`). `cat -A` the pasted text
   if unsure (`EOF$` = clean, `EOF $` / `EOF^M$` = broken).
3. **Bracketed-paste split.** Very long pastes can split mid-block;
   the shell executes the first half and waits inside the heredoc.
   Fix: shorter blocks, or stage via a file the agent wrote.
4. **zsh word-splitting/interactive quirks.** `read -p`, unquoted
   `$VAR`, glob characters in pasted JSON — see `AGENTS.md`
   (tooling section) for the standing list; do not duplicate it here.

## Handoff rules (agent side)

1. **Default to heredoc-free one-liners** for generated files:
   `printf '%s\n' '<line1>' '<line2>' > /tmp/file` — single logical
   line, no terminator to lose. Quote with single quotes; JSON
   double quotes survive untouched.
2. If a heredoc is unavoidable: fence it visibly, put the terminator
   at column 0 with a comment (`# ^^^ EOF must start at column 0`),
   and add the `Ctrl-C` + re-issue note.
3. Never emit `read -p`/`read -rsp` (bash-isms die in zsh with
   `-p: no coprocess` and an EMPTY variable); use
   `read -s "VAR?prompt: "` or plain `export VAR=value`.
4. After any paste that includes a heredoc, tell the human how to
   verify: `cat /tmp/file` (or `head -c 200`) before the consuming
   command runs.
5. Keep blocks short: one heredoc per message max; credential minting
   (user-shell step, MATERIAL-adjacent) always goes printf-style.
6. One action per paste: keep each pasted command to a single short line —
   a `&&` chain that wraps visually can split on paste and execute as
   fragments (observed twice with `git -C <dir>` losing its argument).
   Prefer `cd <dir> && ...` over `git -C <dir>` in pastes. End every
   destructive or multi-step paste with a verify-after
   (`... || echo OK-<cosa>`) so a partial run is visible, never silent.
7. **Budget the width: 80 characters per pasted line, measured.** The
   clipboard path renders narrow, and the failure is not only a split —
   it is character LOSS at the wrap point. Measured on 2026-11-06, same
   human, same terminal, one session: 158 chars → three fragments; 128 →
   two; 104 and 94 → truncated mid-token (`rm /tmp/g.en`, a command
   ending in `&& rm /tmp/g.env` that lost its last character); 79 and
   below → never failed. A wrapped `&&` chain leaves a HALF-RUN state:
   the first command applied, the cleanup never ran. Count the line
   before sending it; if it does not fit, split it into separate
   independent commands (no `&&`) and say "una por una".
8. **Never put a capability inside a pasted command.** A broken paste
   executes its own fragments, so the fragment itself is printed by the
   shell: a torn `curl ... "$URL"` produced
   `sh: line 2: https://ntfy.sh/<topic>: No such file or directory` and
   leaked a live ntfy topic into the transcript — a leak that no
   `-o /dev/null` on the *intact* command would have prevented. Values
   (tokens, topic URLs, passwords) go into a file the human writes with a
   short command that never echoes them; the pasted commands only
   reference the file.
9. **Silence writers that echo: `tee` prints what it writes.**
   `... | sudo tee /etc/<file>` without `>/dev/null` prints the secret
   to stdout — the same live topic leaked a second time, after rule 8
   was already written, on 2026-11-06. Root-file writes go
   `... | sudo tee /etc/<file> >/dev/null`, and the verify-after is
   shape-only (`stat -c '%a %U'`, byte count, `http_code`), never the value.
10. Never background a command that may prompt (`&`, `nohup ... &`).
   A backgrounded `doas`/password read gets SIGTTIN/SIGTTOU-stopped:
   it does not fail, it hangs forever in the job table with no error.
   Privileged reads run foreground only, with the prompt announced up
   front; compress latency by batching MORE commands per paste, never
   by backgrounding. (Standing wall: agent shell has no tty, `doas`
   has no persist — see
   `docs/til/2026-11-02-doas-no-persist-tty-tickets.md`.)
11. Bound every streaming or long capture before handing it over
   (`... 2>&1 | head -N`, `timeout Ns ... | head -N`). An unbounded
   `cilium-dbg monitor`, `tcpdump`, or `watch` paste floods/wraps the
   chat and truncates mid-line, destroying the evidence it was meant
   to carry. `head -N` bounds the paste, it does not filter the
   source — say which source-side filter (`--type`, BPF expr) was
   used, or "no drops seen" means "nothing beyond line N was seen".

## References

- `AGENTS.md` tooling section (zsh: read, word-splitting, proving
  the searcher matches) — the shell-truth SSOT, referenced not copied.
- `docs/conventions/rustfs-ops.md` shell-gotcha note (the `read`
  incident that motivated this skill).
