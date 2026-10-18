# TIL: a re-created `Secret` raises no Reloader event (the README says otherwise)

Date: 2026-10-18. Found while rotating the leaked Forgejo server TLS key.

## What you see

Delete a `Secret` that a workload watches, let the controller re-create it, and the workload
keeps running on the old material. Reloader's log shows nothing for the re-create — only the
earlier in-place update:

```text
time="2026-10-18T15:30:14Z" level=info msg="Changes detected in 'forgejo-server-tls' of type 'SECRET' in namespace 'forgejo'; updated 'forgejo-forgejo' of ..."
```

The re-create at 15:42 produced no line at all, and the Deployment's `.metadata.generation` did
not move. Both are the evidence; the absence of an event is the signal.

## Why

Reloader with `--reload-strategy=annotations` still gates *create* events behind
`--reload-on-create`, which defaults to `false` — "ConfigMaps/Secrets creations have no effect on
referencing workloads". An in-place update is handled; a delete followed by a create never
becomes one.

The upstream README contradicts this. Under Reload Strategies it claims that in `annotations`
mode "a ConfigMap or Secret that is deleted and re-created will still trigger a reload (since
previous state is not tracked)". That reasoning is about not needing prior state to compute the
hash — it does not exempt the event from the create gate. Observed behaviour wins.

## The trap next to the fix

`syncAfterRestart: true` looks like the way to close the gap. It is not: paired with
`reloadOnCreate` it makes Reloader re-evaluate every tracked workload on each restart and re-roll
the whole cluster (stakater/Reloader#1016). The fix is `reloadOnCreate: true` **without**
`syncAfterRestart`.

## Next time

* Enable `reloadOnCreate` before trusting Reloader with a delete-and-recreate rotation.
* Prove a rotation by the effect (the handshake, the consumer's log), never by the `Secret`
  existing.
* When behaviour and the docs disagree, trust the field: a missing log line and an unchanged
  `generation` are the evidence.
