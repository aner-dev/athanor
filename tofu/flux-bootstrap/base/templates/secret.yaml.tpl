apiVersion: v1
kind: Secret
metadata:
  name: flux-system
  namespace: flux-system
type: Opaque
data:
  identity: ${base64encode(trimspace(private_key))}
  known_hosts: ${base64encode(trimspace(known_hosts))}
# I had a lot of trouble with the parsing of this .tpl file so I will wait to see if it works as it is and was.
# recommended new code by chatgpt:
# apiVersion: v1
# kind: Secret
# metadata:
#   name: ${name}
#   namespace: flux-system
# type: Opaque
# stringData:
#   identity: |
#     ${private_key}
#   known_hosts: |
#     ${known_hosts}
