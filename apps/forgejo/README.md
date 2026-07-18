# ssh `loadbalancer`
- I don't need to expose the ssh service through a `type: loadBalancer` service due to headscale & HTTPS over SSH. 
- exposing an `ssh port` is a high security risk 
- it actually is the most widely attacked port of the internet
# Storage
- `kind: Pooler`: `PgBouncer` should wait until experiencing a connection timeout after deploying forgejo.
- isn't necessary nor is it suitable to deploy now.

