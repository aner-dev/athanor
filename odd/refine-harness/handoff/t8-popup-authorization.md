# Handoff T8 — the credential pop-up is the authorization

Date: 2026-11-11. Route: inline (parent), lane `L2-L3 local`.

## Trigger

Owner correction while executing T7: the agent asked a prose permission question before
fetching the OpenBao root token, then ran `eval "$(mise run bao:auth)"` anyway. The owner's
words: the pop-up was going to be allowed — running the eval directly, and letting the
KeePassXC dialog gate it, is the whole ceremony.

## What changed

- `AGENTS.md` host-credentials bullet: the pop-up IS the authorization; run the eval
  directly, a prose "can I fetch the token?" question before it is redundant friction, and
  a dismissed dialog is the denial.
- `docs/conventions/host-credential-standard.md` §4: the same rule stated where it is
  normative, keeping "the grant never carries over to the next operation" intact. Asking
  and authorizing were being conflated: asking is the pop-up, not a chat message.

## Why it is a rule and not a preference

The pop-up already carries every property a permission question needs — it is per
operation, it names the credential, it is the human's own act, and a denial is
unambiguous. A chat question adds a roundtrip without adding consent, and it teaches the
wrong model (that the agent's message is the gate). The one-pop-up invariant also stops
being special: an agent that runs the eval is doing the ordinary thing, not requesting an
exception.

## Checks

`scripts/check-vocabulary.sh` exit 0, 0 NEW. No code, no manifest, no ADR touched, so
L2/L3 have nothing to prove and `check-adr.sh` is unaffected.
