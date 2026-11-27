# kubectl get -o yaml oculta managedFields: pasá --show-managed-fields

## Contexto

Un manager desconocido `app` parecía revertir un VMProbe en vivo. El `kubectl
get vmprobe -o yaml` normal no mostraba nada útil sobre quién escribía qué.

## Sorpresa

`kubectl` **recorta `managedFields` desde k8s 1.21**: un `-o yaml` pelado no
prueba nada sobre ownership — hay que pasar `--show-managed-fields` explícito.
Con eso, el misterio se resolvió en una lectura: `app` solo posee `f:status`
(es el victoria-metrics-operator; su binario distroless corre como `/app` y el
apiserver usa el User-Agent como manager cuando el cliente no declara
fieldManager), mientras `kustomize-controller` posee todo `f:spec`. No había
pelea: dos managers, campos disjuntos, live == repo.

## La próxima vez

Ante un "¿quién revirtió esto?": `kubectl get <tipo> -A -o json
--show-managed-fields` primero, y leer `manager × operation × fieldsV1 × time`.
`Update` + todo `f:spec` + tiempo avanzando = fight real; `status`-only =
benigno. Tabla de ownership: `docs/conventions/vm-crd-standard.md` §6.
Evidencia: `odd/tasks/extra-fallout.md` T3.
