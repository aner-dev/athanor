# Jellyfin provisioning declarativo — seed XML + reconcile por API

Fase 2 del Cine Harness (opera sobre Fase 1 mergeada): cero clicks en el wizard y en usuarios/librerías; seed de `system.xml` por ConfigMap + Job idempotente contra la API. Pre-merge sin tocar clúster live.

Status: Active
Lane: feat/jellyfin-provisioning

## Specs
- S1: "toda esa data de UI, username, etc me gustaría configurarla todo through GitUps y YAML o Config Files"
- S2: "Tener un manifiesto declarado y controlado por agentes antes que configuraciones UI manuales"
- S3: "through XML Code y API podemos configurar todo y ahorrar toda la UI"
- S4: "ejecutalo de punta a punta" — validación: L2+L3 local + shellcheck del script + lane k3d descartable solo con jellyfin+Job (sin k3d full); alternativa registrada: Job idempotente read-then-write permite validar post-merge en live

## Tasks
- T1 (S1,S3): ConfigMap seed system.xml + initContainer cp -n en jellyfin HelmRelease + corregir comentario stale library.db→jellyfin.db — route: implement, commit
- T2 (S2,S3): reconcile Job/CronJob suspendido + script idempotente (librerías movies/tv/youtube, admin, policy, prefs, keys; diff-antes-de-POST) — route: implement, commit
- T3 (S2): entrada admin_password en contrato ESO (apply brokered por humano) + README pasos operador — route: implement, commit
- T4 (S4): validación L2+L3 + shellcheck + k3d lane jellyfin+Job — route: verify, commit

## Log
- L1 (user, verbatim): "Todavía no me parece que hayamos terminado el trabajo con Jellifin ya que toda esa data de UI, username, etc me gustaría configurarla todo through GitUps y YAML o Config Files. Es muchísimo mejor. Tener un manifiesto declarado y controlado por agentes antes que configuraciones UI manuales. Así que podés planear esa implementación. O incluso deberíamos subir un issue a Jellifin ya que no lo permiten. Se me haría raro eso, prefiero controlar todo siempre through API y código, antes que UI Clicking."
- L2 (user, verbatim): "Ok perfecto entonces through XML Code y API podemos configurar todo y ahorrar toda la UI Así que si ya tenés toda la información para crear el plan Abr la feature nueva y ejecutarlo de punta a punta Pero hace falta realmente un K3D Cluster?"
- L3 (2026-11-19): research delegado a gentle-ai-explore (sin shell en worker; jellyfin working-tree no verificado contra forgejo/main). Veredicto: no abrir issue upstream (duplica #17880 + PR #17902); dos capas seed+reconcile; trampas registradas (cp -n nunca bind RO, wizard incompleto + password primero, diff-antes-de-POST en /System/Configuration). K3D: no obligatorio para manifiestos, sí única prueba honesta pre-merge del Job → lane k3d solo jellyfin+Job.
- L4 (2026-11-19): worker T1-T3 devuelto con RED 5 defectos → GREEN 34/34 en harness fake-Jellyfin (/tmp, fuera del repo), kustomize 70/70, kubeconform 334/334, values-subset + label-taxonomy + namespaces PASS, doc-links rojo pre-existente en base (docs/research intacto). Preguntas abiertas del worker: locales es-AR/en/AR (defaults razonables, 1 línea), youtube como tvshows (coherente con preset TV Show by Date), CNP en provisioning/ con precedente tiles (se queda), ExternalSecret jellyfin-admin NO ready hasta apply humano del contrato → follow-up slice.
