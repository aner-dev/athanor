# ADR-115: Agent Exec Lanes — Read-Only by Default, Mutation by Ceremony

- **Status:** Accepted
- **Date:** 2026-11-11
- **Deciders:** Aner
- **Technical Domain:** Security / Cluster Access / Agentic Ops
- **Supersedes:** ADR-080 (Read-Only Observer Identity for AI Agents)
- **Related ADRs:** ADR-038 (least-privilege ServiceAccounts), ADR-048 (SA-token policies), ADR-112 (scoped debug capability, host plane — scopes, does not supersede)

## Context

ADR-080 answered a real question (how does an agent get eyes without hands?) with a
structural denial: no `pods/exec`, ever (080 §3). Two facts make that denial
inoperable rather than merely strict:

1. **ADR-080 never became binding.** Its Status is `Proposed`, so nothing in the repo
   was ever required to honour it — and nothing does. The house skills that need an
   in-pod CLI already order `kubectl exec` as the only access path:
   `headscale-operator` (`kubectl -n headscale-system exec sts/headscale-sample -c
   headscale -- headscale <args>`) and `bao-operator` (the consumer-pod digest read).
   Those commands are read-only, and they are the difference between a verdict and a
   paste-roundtrip.
2. **A record the practice contradicts is worse than no record.** A reader who finds
   080 learns a rule the repo breaks daily. That is how doctrine rots: the rule stops
   being read, and with it the parts of 080 that are still right.

The same denial also prices the verb wrongly. `get`/`list`, a read-only in-pod admin
CLI, and a mutating CLI command are three different blast radii, and one credential
class cannot price all three. The owner's standing order for this refinement
(`odd/tasks/refine-harness.md` S1/S5) is to keep the discipline and make it scale with
blast radius instead of being one-size-fits-all.

## Decision Drivers

- Least privilege, expressed per verb instead of per identity.
- The alternative to a read-only exec is not safety, it is human relay: slower, and
  less auditable, because the command that produced a verdict is never written down.
- Doctrine must be enforceable or absent — never a Proposed file the practice refutes.
- A mutation must cost a decision by a human, and the cost must track what it touches.

## Decision

1. **Read-only is the default and needs no per-case authorization.** Every lane may
   run `get`, `list`, `describe`, `logs`, and read-only in-pod admin CLI invocations
   whose argv only reads state (state censuses, user/access listings, digest compares),
   provided the output is FORMA — names, labels, states, keys, counts — and never
   MATERIAL (a token, password, key, or any `Secret` payload).
2. **The read-only class is named, per lane, in a skill.** A command is read-only
   because a skill lists it in that class, not because an agent judged it harmless.
   Adding a command to the class is a docs change to that skill, reviewed like any
   other. Anything not listed is treated as mutating.
3. **Lanes price the verb, using the values `check-odd-plan.sh` enforces.** `L2-L3 local`
   (docs/values-only) touches no cluster. `instant` runs render/schema. `disposable-full`
   runs an ephemeral k3d cluster where the agent has full hands, because the blast radius
   is thrown away at teardown. `live` is read-only always, and mutating only by ceremony
   (§4). A plan's `Lane:` line names exactly one of those values, so the lane a task
   claims is machine-checked rather than asserted.
4. **Mutation requires a ceremony that scales with the blast radius.** A mutation is
   authorized per operation, naming the exact command and the object it touches, and
   the authorization is recorded verbatim in the plan's log. One grant, one operation:
   no standing mutation authority, no batch approvals, and no speculative creation
   (no preauthkey, token, or record minted "in case it is needed"). A ceremony that
   cannot name its object is not a ceremony.
5. **No credential is granted by this ADR.** No admin kubeconfig enters a sandbox, no
   `~/.vault-token` is written, no token travels in argv where it lands in history or
   logs, and the analyst identity is never a standing cluster-admin. The read-only exec
   class runs under an explicitly authorized, session-scoped credential.
6. **ADR-080's surviving parts are carried forward deliberately.** The prohibition on
   handing a sandbox the admin kubeconfig (080 §1) stands unchanged. The
   `agent-observer` ClusterRole (080 §2) remains a valid optional hardening for pure
   API reads — it grants no exec, so it cannot carry §1 of this ADR; adopting it is a
   separate decision, not a precondition.
7. **Host plane is out of scope.** ADR-112 governs host-side debugging (read-only doas
   wrapper allowlist + ephemeral privileged pod). This ADR governs cluster-side verbs.
   Neither supersedes the other; both refuse blanket privileges.

## Consequences

- Agents self-serve read verification per lane, and the authorized read commands live
  in skills instead of in someone's memory.
- The repo stops teaching a rule it breaks: superseding 080 removes the contradiction
  at its source, and a skill that orders an exec is now consistent with doctrine.
- Residual risk, stated honestly: an in-pod admin CLI read is app-level FORMA access.
  A token stolen from an agent session can enumerate users, routes, and policies for
  the life of that session. Accepted against the alternative (human relay with no
  written command). MATERIAL stays out of reach, which is the boundary that matters.
- Cost: every new read-only command is a reviewed docs change. That is the price of
  "named, not judged", and it is cheaper than an unenforceable blanket denial.
