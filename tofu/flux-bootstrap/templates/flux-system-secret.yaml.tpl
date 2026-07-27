apiVersion: v1
kind: Secret
metadata:
  name: flux-system
  namespace: flux-system
type: Opaque
stringData:
  identity: |
${indent(4, identity)}
  known_hosts: |
${indent(4, known_hosts)}
