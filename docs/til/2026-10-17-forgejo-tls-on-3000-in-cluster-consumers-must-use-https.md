# TIL: a Go TLS server answers a plaintext request with `400 Bad Request` — and Forgejo serves TLS on :3000

Date: 2026-10-17

## Context

`forgejo-runner` sat in `CrashLoopBackOff` for hours, 92 restarts, with a single log line:

```
level=error msg="fail to invoke Declare" error="internal: 400 Bad Request"
```

The obvious suspects were all wrong. The runner was not failing on TLS trust, not on
NetworkPolicy, and not on the gateway: it talks to
`http://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/`, a direct ClusterIP Service, and
it had been doing so since before the `:9443` lane existed.

The trigger was a change made for a different reason: to keep the Forgejo UI reachable while
`cilium/cilium#49297` blocks the Gateway's L7 path, Forgejo was switched to terminate TLS
itself, so its container now speaks **HTTPS on port 3000**.

## Surprise

`400 Bad Request` was not an application error at all — it was the TLS server rejecting a
plaintext HTTP request. From a pod in the same namespace:

```
http://<clusterIP>:3000/api/healthz   -> 400
     body: "Client sent an HTTP request to an HTTPS server."
https://<clusterIP>:3000/api/healthz  -> 200
```

That body is Go's `http.Server` talking, and it is the whole diagnosis in one sentence. The
runner's client surfaced only `400 Bad Request`, dropping the body that named the cause.

Second surprise: the runner's URL existed in **three different versions**, none agreeing.
Git's base manifest had the correct `https://…svc.cluster.local:3000/`; the live HelmRelease
declared `https://forgejo.athanor.local/` (no port — which would have hit the still-broken
`:443`); the live Deployment still ran the pre-change `http://…:3000/`. A config value that
lives in more than one layer can be simultaneously wrong in two of them while git looks fine.

## What to do next time

- A `400` from a service that should answer `200` may be a **protocol** mismatch, not a
  payload one. Before touching policies, headers, or tokens, read the response **body** — the
  client often discards the part that names the cause.
- Test both schemes against the same target before blaming the network:
  `curl` (http) and `curl -sk` (https) to the same `host:port`. One `400` + one `200` is a
  complete diagnosis of "misconfigured scheme".
- When a service is made to terminate TLS on a port that used to be plaintext, every in-cluster
  consumer of that port is affected, including ones that never appear in the change's diff.
  Grep for the port and for `http://` consumers of the Service before shipping it.
- Compare git, the live custom resource, and the live workload when diagnosing a config value.
  Drift can exist at every layer separately, and "the manifest says X" is not evidence about
  what is running.
- Helm reports `Ready=True / Released=True` even when the rendered workload no longer matches
  the declared values; a release from a date earlier than the manifest change means no upgrade
  happened. Check the release secret's creation date, not just the conditions.

## Related

- `odd/tasks/fix-gateway-403.md` — RUN-1 (this defect, root-caused) and F3 (the L4 lane).
- `2026-10-17-cilium-gateway-tls-passthrough-still-uses-envoy.md` — why the `:9443` lane was
  rebuilt as pure L4 in the same session.
