# `custom-columns` on `.data` Prints Secret Values

## Context

Verifying that `Certificate/forgejo-server-wildcard` (Secret `forgejo-server-tls`, ns `forgejo`)
had picked up a new SAN, I wanted only the Secret's key names and ran:

    kubectl get secret forgejo-server-tls -n forgejo \
      -o custom-columns='NAME:.metadata.name,AGE:.metadata.creationTimestamp,KEYS:.data'

The column label `KEYS` was aspirational. `custom-columns` dereferences whatever path it is
given, so `.data` printed the whole base64 map — `ca.crt`, `tls.crt`, `tls.key` — and the private
key of the Forgejo server certificate went into the session transcript.

## Surprise

Every "just list the keys" idiom that reads `.data` prints the values, because `.data` **is** the
values:

- `-o custom-columns='KEYS:.data'` — what I ran. Leaks.
- `-o jsonpath='{.data}'` — leaks exactly the same way; it is not a safer sibling.
- `-o yaml`, `-o json`, `kubectl describe` — leak by definition.

Only a Go template that ranges over the map and prints the key alone is safe:

    -o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'

Two knock-on lessons. The value I actually wanted — the SAN — is a property of the **served**
certificate, so `openssl s_client -connect HOST:PORT </dev/null | openssl x509 -noout -text`
answers the original question without touching the Secret at all. And the leak is not cleanable
by deleting a log line: agent sessions in this repo are transmitted to a model provider, so a
value printed into a transcript has left the cluster. Rotation is the only remediation.

## Next Time

Name Secrets, never dereference them. If the question is about a certificate, ask the handshake;
if it is about a credential, ask the consumer's log or its `ExternalSecret` condition. Keep
`-o go-template` for the rare case where the key *name* is the answer, and treat any command that
mentions `.data` as a command that is about to print a secret.
