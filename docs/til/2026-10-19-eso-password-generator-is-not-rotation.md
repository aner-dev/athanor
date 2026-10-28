# TIL: a value generator is not a rotation mechanism

Date: 2026-10-19. From the rotation-readiness decision in
[ADR-088](../adr/088-secret-payload-contract.md) §4–§5.

## What you see

The appealing design is "let the operator own the value": an ESO `Password` generator supplies the
property and `PushSecret` writes it into OpenBao, so the credential "rotates by itself".

What the components actually do:

- `generators/v1/password/password.go` produces a **new random value on every call** — every
  reconcile, not on a schedule. Left alone, ESO pushes a fresh value on each refresh: hourly churn,
  not rotation. Every consumer flaps.
- `updatePolicy: IfNotExists` stops the churn — by never touching an existing value again. That
  gates **creation**, not rotation. With it, "rotation" never happens at all.
- A `remoteRef` names one path and one property, and `PushSecret` has no second slot: there is no
  way to express a blue/green pair, so the window where the old and the new credential are both
  valid — the entire point of rotating without downtime — cannot be represented.

## Why

A generator answers "what value should exist now", not "when should the value change". Rotation
needs three things and only the third is what the operator offers:

1. a **trigger** — something that decides *when* to change it;
2. **two live paths** — so a consumer can move from the old value to the new one;
3. a **writer** — an identity allowed to update the value.

ESO supplies (3) as a broad, application-scoped write identity and expresses (1) only as
"every `refreshInterval`". And KV itself has no rotation engine at all: a value changes only when
something writes it, which is why the tempting shortcut ends up being the *only* thing writing.

## Next time

* Keep creation and rotation separate: a generator is fine for **creating** a missing property
  (`mise run bao:converge` uses one, and only when the property is absent), never as the rotation
  path.
* Model rotation as an explicit act (`converge --rotate <path>.<property>`), performed after the
  provider has changed the value.
* If it is ever automated, the design is pinned cadence + dual paths + `checkAndSet` — and the
  schema records *whose* job it is (`rotationClass` / `rotationOwner`) before any write policy is
  granted.
