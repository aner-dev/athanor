# Rationale (why the ceremony is shaped this way)

- **The human's act is the decision, not the keystroke.** Scope grants are
  authorization decisions. Under ADR-111 the agent derives the credential — it
  already holds an admin PAT, so refusing the derivation bought ceremony, not
  safety (the same power, no audit trail, one pop-up per command). What the
  human keeps is the decision: an ack on the exact request, recorded in the
  plan's Log.
- **The bound is mechanical, and it is the manifest.** An agent that could mint
  any scope could widen its own authority silently. The refusal has to be
  parse-time, before a network call: `scripts/host-mint.manifest` (per-account
  ceiling, deny by default, `all` refused structurally) plus the `BAO_TOKEN`
  gate plus the audit line whose token id `host:revoke` deletes. An ack alone
  would be theater; the doc and the code must say so out loud (ADR-111 D2).
- **The ack is specific or it is worthless.** The nonce is the sha256 of
  account + scopes + purpose, so a changed request cannot ride on an earlier
  yes. That is specificity, not enforcement — and calling it enforcement is the
  exact failure this rationale exists to prevent.
- **Verify-by-effect:** reading a credential back to "check" it prints
  MATERIAL and proves nothing about the consumer path. A scoped consumer
  operation proves the whole chain (secret → ESO → app → API).
- **Measured grants stay measured.** `gt-check-scopes.manifest` lists what an
  account HOLDS (evidence with a date); the ceiling lists what it MAY BE GIVEN
  (a bound). `host:mint -- status` asserts granted ⊆ ceiling, which is how the
  two files stay honest without merging two different questions into one.
- **Use is not rotation.** `host:seed` creates absent records as plumbing and
  refuses to overwrite a present property without `--rotate` + an ack (D5),
  because a blind overwrite invalidates whatever consumer already holds the
  value — the 2026-10 incident behind the converge guard.
- **No duplication:** scope model and lifecycle WHAT live in
  `docs/conventions/forgejo-token-lifecycle.md`; the authorization model in
  ADR-111; the flags in `scripts/host-mint.sh`. This skill is the ordered
  runtime choreography that consumes those.
