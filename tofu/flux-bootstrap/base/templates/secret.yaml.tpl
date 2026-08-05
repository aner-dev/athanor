apiVersion: v1
kind: Secret
metadata:
  name: flux-system
  namespace: flux-system
type: Opaque
data:
  identity: ${base64encode(trimspace(private_key))}
  known_hosts: ${base64encode(trimspace(known_hosts))}
