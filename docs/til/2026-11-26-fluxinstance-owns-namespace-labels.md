# FluxInstance owns the Namespace object: live kubectl labels get reverted

## Contexto

El namespace `flux-system` necesitaba `athanor.io/metrics-scrape: "true"` (el CCNP
de ingress y el egress de blackbox lo usan como gate). El repo lo declara en
`base/namespace.yaml`, pero en vivo faltaba. `kubectl label namespace` lo puso,
se verificó, y <5 min después ya no estaba (`managedFields.manager=flux-operator`).

## Sorpresa

El escritor vivo del objeto Namespace es el FluxInstance (flux-operator, con su
propio reconcile cada 5m): pisa cualquier label que no esté en su estado deseado,
**incluyendo labels que otra kustomization declara**. No hay pelea entre capas que
arreglar — hay un solo dueño y es la instancia. Pausar su reconcile
(`fluxcd.controlplane.io/reconcile=disabled` en el FluxInstance vivo) congela los
labels para verificar; el fix durable es un patch `Namespace` dentro de
`kustomize.patches` del `flux-instance.yaml` (el `target` NO lleva `namespace`,
quirk del operador documentado en ese mismo archivo).

## La próxima vez

Antes de verificar en vivo una policy gateada por label de namespace en un ns
gestionado por FluxInstance: mirá `managedFields` primero. Los labels durables de
esos namespaces van en los patches de la instancia, nunca en `kubectl label` ni
solo en `base/namespace.yaml`.
