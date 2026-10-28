# TIL: ESO normalizes the *path* and never the *property* name

Date: 2026-10-19. Found while reconciling the OpenBao payloads to
[the payload contract](../conventions/external-secrets-contract.md).

## What you see

The same KV property was stored twice, under two spellings, in one record:

```text
secret/k8s/cert-manager/desec      api-token, token      # live
contract                             api_token            # intended
```

Which one a consumer actually read was decided by whatever the manifest happened to spell,
because `remoteRef.property` is a plain string comparison against the KV key. Neither spelling
was wrong to ESO, so nothing ever complained.

In the same record, the *key form* was forgiving in the other direction: `remoteRef.key` accepted
`secret/data/k8s/rustfs/rustfs` **and** `k8s/rustfs/rustfs` and resolved both. A key form silently
regressed once (`3d7213c` → `2f9a805`) and no check caught it.

## Why

ESO reconciles the path and then does not reconcile the name.

- On the path, ESO parses `remoteRef.key`, strips a leading mount and an optional `data/` segment,
  and builds the API path itself (`providers/v1/vault/client_get.go`, `buildPath`). Two spellings
  therefore mean one path — the wrong spelling is tolerated silently.
- On the property, there is no parsing at all: the KVv2 read returns the record's key/value map and
  `property` is looked up literally. `api-token` and `api_token` are two different keys, and a
  record may hold both.

The corollary bites an audit that compares identifiers too eagerly. The KV property is canonical
`snake_case`; the target Secret key is *the consumer's* spelling. `runner_uuid` → `RUNNER_UUID` and
`db_username` → `FORGEJO__DATABASE__USER` are correct, not drift. Only one of the two names has a
rule.

## Next time

* Canonicalize the path, and never trust that a *key* matched: a duplicate alias pair means one of
  the two values is stale and unreachable, and nothing reports it.
* Declare the property name and its target key as separate fields, so the difference is a declared
  mapping instead of a guess.
* When comparing contract to cluster, string-compare property→property; compare property→Secret key
  only through the declared mapping, or the audit flags every `SCREAMING_CASE` consumer key.
