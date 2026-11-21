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
- T4 (S4): validación L2+L3 + shellcheck + lane jellyfin+Job (podman fallback: k3d rootless bloqueado por cgroup delegation) + fixes del script — route: verify, commit

## Log
- L1 (user, verbatim): "Todavía no me parece que hayamos terminado el trabajo con Jellifin ya que toda esa data de UI, username, etc me gustaría configurarla todo through GitUps y YAML o Config Files. Es muchísimo mejor. Tener un manifiesto declarado y controlado por agentes antes que configuraciones UI manuales. Así que podés planear esa implementación. O incluso deberíamos subir un issue a Jellifin ya que no lo permiten. Se me haría raro eso, prefiero controlar todo siempre through API y código, antes que UI Clicking."
- L2 (user, verbatim): "Ok perfecto entonces through XML Code y API podemos configurar todo y ahorrar toda la UI Así que si ya tenés toda la información para crear el plan Abr la feature nueva y ejecutarlo de punta a punta Pero hace falta realmente un K3D Cluster?"
- L3 (2026-11-19): research delegado a gentle-ai-explore (sin shell en worker; jellyfin working-tree no verificado contra forgejo/main). Veredicto: no abrir issue upstream (duplica #17880 + PR #17902); dos capas seed+reconcile; trampas registradas (cp -n nunca bind RO, wizard incompleto + password primero, diff-antes-de-POST en /System/Configuration). K3D: no obligatorio para manifiestos, sí única prueba honesta pre-merge del Job → lane k3d solo jellyfin+Job.
- L4 (2026-11-19): worker T1-T3 devuelto con RED 5 defectos → GREEN 34/34 en harness fake-Jellyfin (/tmp, fuera del repo), kustomize 70/70, kubeconform 334/334, values-subset + label-taxonomy + namespaces PASS, doc-links rojo pre-existente en base (docs/research intacto). Preguntas abiertas del worker: locales es-AR/en/AR (defaults razonables, 1 línea), youtube como tvshows (coherente con preset TV Show by Date), CNP en provisioning/ con precedente tiles (se queda), ExternalSecret jellyfin-admin NO ready hasta apply humano del contrato → follow-up slice.
- L5 (2026-11-19): T4 lane por podman (k3d rootless imposible: `cgroup v2 controllers are not delegated for rootless`, pide root one-time; registrado, no es bug del slice). Evidencia contra server REAL 13.0.0 (pinned digest): seed sobrevive boot con wizard=false; 5 bugs del script encontrados y fixeados por la lane — (1) /health devuelve texto plano, crash json; (2) POST /Startup/User 404 sin bootstrap GET previo (solo el GET corre InitializeAsync); (3) X-Emby-Token ignorado en v13 (legacy gate) → Authorization MediaBrowser Token=; (4) retry 503 en Public+bootstrap (health 200 precede API ready); (5) GET Policy 405 en v13 → leer Policy desde GET /Users/{id}. Final: run exit 0 (admin+wizard+auth+3 librerías+key, resto in sync sin POST), rerun exit 0 cero POSTs mutantes. Teardown lane-owned, probe env jfprobe también limpiado.
- L6 (2026-11-19): ceremony contrato completa con root: probe ok tras --root (el child de sesión es read-only por diseño), valor openssl 48 chars puesto y shreddeado (nunca impreso), converge, validate, audit 0 errores, audit --live 0 errores + 3 avisos pre-existentes (uno a revisar: live-extra secret/k8s/media/jellyfin.admin_username — nadie lo puso en esta lane). El gate missing-manifest se cerró shippeando apps/media/jellyfin/base/security/external-secret.yaml (mold lidarr) en vez de allowlistear. Principal quedó con el insert staged de la corrida fallida — no lo toco (prohibido), avisar al humano.
