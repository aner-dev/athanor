# doas does not persist and the agent shell has no tty — background doas is impossible

## Context

The 2026-11-02 triage needed ~20 human-relayed `doas` batches because
every privileged read (`bpftool`, `iptables-save -c`, `ss -tnp`) had to
be pasted by the human. The obvious shortcut — "just background it" —
does not exist.

## Surprise

Two independent facts combine into a hard wall:

- The agent shell has no tty, so `doas` always prompts for a password;
  there is no cached credential to reuse.
- `doas` has no persist/remember option in this setup (no timestamp
  ticket like `sudo -v`): every invocation prompts, even back-to-back
  ones in the same minute.

A backgrounded (`&`) process that tries to read the password gets
SIGTTIN/SIGTTOU-stopped instead: it does not fail loudly, it just hangs
forever in the job table. Background doas is not slow — it is impossible.

## What to do next time

- Never `&` a command that may prompt. Foreground only, with the prompt
  announced up front so the human is already at the keyboard.
- Batch privileged reads into FEWER pastes (one block, several
  commands), not backgrounded ones — latency comes from human roundtrips,
  and batching is the only legal compression.
- Structural fix (not this TIL's scope): T2's scoped read-only doas
  wrapper + ephemeral debug pod exist precisely because this wall is
  permanent. See `odd/tasks/datapath-debug-harness.md` T2.

## Related

- `.agents/skills/shell-paste-harness/SKILL.md` — the bg-doas
  SIGTTOU/SIGTTIN rule (T1 addition).
