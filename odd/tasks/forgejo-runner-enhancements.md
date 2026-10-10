# Forgejo Runner Enhancements

## Objective
Actualizar y mejorar la configuración del Forgejo Runner en el clúster homelab para mantenerlo actualizado, preparar soporte futuro para GPU, ajustar recursos según el hardware disponible y optimizar logs para integración con Loki/Grafana. Además, establecer estrategias documentadas para imágenes, networking, storage, observabilidad y security.

## Problem
El manifiesto actual del Forgejo Runner usa una imagen específica (tag 13.2.0) que puede quedar desactualizada, no incluye etiquetas para runners con GPU, carece de definiciones explícitas de recursos (requests/limits) y su configuración de logs no está optimizada para un sistema de agregación como Loki. Además, faltan estrategias documentadas claras para:
- Gestión segura de imágenes de contenedor (SSOT)
- Política de red Cilium necesaria
- Justificación de por qué no se requiere backup especializado
- Explicación de su integración con la observabilidad del clúster
- Manejo seguro de credentials y configuración de security

## Why
- Mantener la imagen actualizada asegura parches de seguridad y mejoras de rendimiento.
- Añadir una etiqueta de GPU permite futuros workloads que requieran aceleración sin necesidad de cambiar el manifiesto nuevamente.
- Definir requests/limits evita que el runner consuma excesivos recursos en el nodo único y garantiza calidad de servicio.
- Optimizar los logs facilita la observabilidad mediante Loki y Grafana, ya que se planea desplegarlos.
- Documentar estrategias asegura que el equipo conozca las decisiones de diseño y su propósito, evitando re-trabajo y asegurando consistencia.
- Documentar el manejo de credentials asegura el cumplimiento con las constraints de seguridad del proyecto (SOPS/Teller) y evita exposiciones innecesarias.

## Scope
- Archivo: `apps/forgejo-runner/base/helm-release.yaml` (valores Helm)
- Archivo: `apps/forgejo-runner/base/kustomization.yaml` (si se requiere añadir parches)
- Archivo: `apps/forgejo-runner/README.md` (actualizar documentación con todas las estrategias)
- Archivo: `docs/conventions/registry-usage.md` (nuevo: documento de estrategia de imágenes)
- Archivo: `apps/forgejo-runner/base/networking/forgejo-runner-app-cnp.yaml` (nuevo: Cilium Network Policy)
- No se modificarán manifiestos de otras apps, clústeres o infraestructura de Tofu.

## Constraints
- No se debe romper la compatibilidad con el chart `app-template`.
- Los cambios deben ser reversibles y no afectar a otras aplicaciones.
- Se debe mantener la capacidad de runner en 1 (actual).
- No se requiere GPU actualmente; la etiqueta es solo para futuro uso.
- **Todas las estrategias listadas abajo están pendientes de autorización explícita para implementación** - ninguna se considera completada hasta que su tarea correspondiente esté marcada como "done" en el todo list.

## Actionable Checklist (Tareas)
- [x] Actualizar la imagen del runner a la última versión estable disponible en `code.forgejo.org/forgejo/runner`.
- [x] Añadir una etiqueta de runner con soporte GPU (p.ej., `gpu-latest:docker://forgejo.athanor.local/athanor/ci/gpu-runner@<digest>`) al lista de labels en el ConfigMap del runner.
- [x] Analizar el hardware del nodo (CPU: 12 hilos, RAM: 27 GiB) y definir `resources.requests` y `resources.limits` para el contenedor principal en the HelmRelease.
- [x] Optimizar la configuración de logs: ajustar nivel a `info` (o `debug` si se necesita trazado) y considerar formato JSON para facilitar ingestión por Loki.
- [x] Actualizar el README.md: incluir la nueva etiqueta de GPU, actualizar tabla de digests si corresponde, y agregar sección sobre recursos y logs.
- [x] Documentar estrategia SSOT para imágenes: usar containerd mirroring sin fallback público (Opción B) con registro privado de Forgejo como única fuente de imágenes.
- [x] Crear y documentar la Cilium Network Policy para el Forgejo Runner daemon siguiendo ADR-061.
- [x] Documentar la Storage Strategy explicando por qué no se requiere backup S3/RustFS especializado.
- [x] Documentar la Observability Strategy explicando su integración con Loki/Grafana y falta de métricas.
- [x] Documentar la Security Strategy explicando manejo de credentials via SOPS/Teller y configuración de SecurityContext.
- [ ] Configurar stub‑domain en CoreDNS para que forgejo.athanor.local resuelva vía Blocky (GitOps ConfigMap)
- [x] (Opcional) Crear `docs/conventions/registry-usage.md` con detalles del flujo de trabajo de imágenes.
- [ ] Añadir `readOnlyRootFilesystem: true` al securityContext del contenedor y montar rutas de escritura necesarias (cache, socket) como volúmenes.
- [ ] Pinchar la imagen del runner por digest inmutable en lugar de usar tag flotante.
- [ ] Resolver el conflicto de montaje entre config y data en `/prefix/etc/runner` separando las rutas (por ejemplo, montar config en subpath distinto o usar directorios separados).
- [ ] Reemplazar el placeholder `<digest>` en la etiqueta `gpu-latest` por un digest real cuando el runner de GPU esté listo, o bien marcar la etiqueta como no utilizable hasta entonces.
- [ ] Persistir el directorio de cache (`/var/cache/actcache`) mediante un volumen (PVC o emptyDir con respaldo) si se requiere que sobreviva a reinicios; de lo contrario, documentarlo explícitamente como efímero.
- [ ] Definir política de evicción o límite de tamaño para el cache (basado en tamaño o tiempo) para evitar crecimiento indefinado y riesgo de ENOSPC.
- [ ] Agregar regla de egress DNS (puerto 53 UDP/TCP) al CiliumNetworkPolicy para permitir resolución de nombres de los FQDNs permitidos.
- [ ] Agregar restricciones de ingress (por ejemplo, default‑deny o reglas explícitas) para reducir la superficie de ataque.
- [ ] Documentar y coordinar timeouts: asegurar que el timeout del runner (`3h`) sea menor o igual al timeout de jobs en Forgejo (`ENDLESS_TASK_TIMEOUT: 3h`, `ABANDONED_JOB_TIMEOUT: 24h`) y explicar la lógica en el README o en una nueva sección de estrategias.
- [ ] Revisar recursos requests/limits basado en monitoreo real de uso (CPU, RAM) bajo cargas representativas para evitar throttling o OOMKill en trabajos pesados.
- [ ] Implementar estrategia de garbage collection para imágenes, contenedores y volúmenes Docker no utilizados (por ejemplo, sidecar cron o configuración interna del runner).
- [ ] Monitorear y ajustar tamaño del PVC de datos (actualmente 1Gi) según uso observado; aumentar si se acerca al límite.
- [ ] Completar los manifiestos de observabilidad (PodScrape, VMScrape, AlertRule) que actualmente están vacíos, siguiendo la estrategia descrita en el README (logs a Loki, métricas de Forgejo).
- [ ] Agregar alertas específicas para caídas del runner, crash loops y alta tasa de fallos de jobs.
- [ ] Alinear la documentación de observabilidad con lo que realmente se implementa: si los manifiestos quedan vacíos, actualizar el README para reflejar el estado actual y evitar brechas entre lo documentado y lo desplegado.

## Authorized Scope
Solo los archivos mencionados en el Scope; no se tocarán manifiestos de otras apps, clústeres o infraestructura de Tofu. **Ninguna tarea se considerará autorizada para implementación hasta que el usuario marque explícitamente su título como "in_progress" o proporcione señal equivalente de autorización.**

## Acceptance Criteria (por tarea)
Cada tarea tendrá sus propios criterios de aceptación definidos cuando se autorice su implementación. Ejemplos:
- **Tarea de imagen**: HelmRelease usa referencia pública (ej.: `docker.io/forgejo/runner`), containerd configurado para mirroring sin fallback, imágenes críticas pusheadas manualmente al registro privado.
- **Tarea de networking**: Archivo `forgejo-runner-app-cnp.yaml` creado con short form per ADR-061, egress solo hacia destinos necesarios, default-deny ingress.
- **Tarea de storage**: Sección "Storage Strategy" añadida a README.md con explicación basada en estado transitorio y protección existente de secrets/Git.
- **Tarea de observability**: Sección "Observability Strategy" añadida a README.md explicando logs vs. métricas y mecanismo de captura pasiva.
- **Tarea de security**: Sección "Security Strategy" añadida a README.md explicando uso de SOPS/Teller para credentials y revisión de SecurityContext.

## Applicable Checks
- `helm template` o `kustomize build` para validar que los manifiestos sean sintácticamente correctos.
- `flux check` o `flux reconcile` para asegurar que el cluster pueda aplicar los cambios.
- Revisión visual de los archivos modificados.
- (Opcional) Despliegue en un worktree y verificación de que el pod arranca y muestra los logs esperados.
- Verificación de que las estrategias documentadas coincidan con las decisiones autorizadas.

## Estado Actual de Tareas (Seguimiento ODD)
- [x] Actualizar la imagen del runner a la última versión estable disponible en `code.forgejo.org/forgejo/runner`: done
- [x] Añadir una etiqueta de runner con soporte GPU (p.ej., `gpu-latest:docker://forgejo.athanor.local/athanor/ci/gpu-runner@<digest>`) al lista de labels en el ConfigMap del runner: done
- [x] Analizar el hardware del nodo (CPU: 12 hilos, RAM: 27 GiB) y definir `resources.requests` y `resources.limits` para el contenedor principal en el HelmRelease: done
- [x] Optimizar la configuración de logs: ajustar nivel a `info` (o `debug` si se necesita trazado) y considerar formato JSON para facilitar ingestión por Loki: done
- [x] Actualizar el README.md: incluir la nueva etiqueta de GPU, actualizar tabla de digests si corresponde, y agregar sección sobre recursos y logs: done
- [x] Documentar estrategia SSOT para imágenes: usar containerd mirroring sin fallback público (Opción B) con registro privado de Forgejo como única fuente de imágenes: done
- [x] Crear y documentar la Cilium Network Policy para el Forgejo Runner daemon siguiendo ADR-061: done
- [x] Documentar la Storage Strategy explicando por qué no se requiere backup S3/RustFS especializado: done
- [x] Documentar la Observability Strategy explicando su integración con Loki/Grafana y falta de métricas: done
- [ ] Configurar stub‑domain en CoreDNS para que forgejo.athanor.local resuelva vía Blocky (GitOps ConfigMap)
- [x] Documentar la Security Strategy explicando manejo de credentials via SOPS/Teller y configuración de SecurityContext: done
- [x] (Opcional) Crear `docs/conventions/registry-usage.md` con detalles del flujo de trabajo de imágenes: done
- [ ] Añadir `readOnlyRootFilesystem: true` al securityContext del contenedor y montar rutas de escritura necesarias (cache, socket) como volúmenes.
- [ ] Pinchar la imagen del runner por digest inmutable en lugar de usar tag flotante.
- [ ] Resolver el conflicto de montaje entre config y data en `/prefix/etc/runner` separando las rutas (por ejemplo, montar config en subpath distinto o usar directorios separados).
- [ ] Reemplazar el placeholder `<digest>` en la etiqueta `gpu-latest` por un digest real cuando el runner de GPU esté listo, o bien marcar la etiqueta como no utilizable hasta entonces.
- [ ] Persistir el directorio de cache (`/var/cache/actcache`) mediante un volumen (PVC o emptyDir con respaldo) si se requiere que sobreviva a reinicios; de lo contrario, documentarlo explícitamente como efímero.
- [ ] Definir política de evicción o límite de tamaño para el cache (basado en tamaño o tiempo) para evitar crecimiento indefinado y riesgo de ENOSPC.
- [ ] Agregar regla de egress DNS (puerto 53 UDP/TCP) al CiliumNetworkPolicy para permitir resolución de nombres de los FQDNs permitidos.
- [ ] Agregar restricciones de ingress (por ejemplo, default‑deny o reglas explícitas) para reducir la superficie de ataque.
- [ ] Documentar y coordinar timeouts: asegurar que el timeout del runner (`3h`) sea menor o igual al timeout de jobs en Forgejo (`ENDLESS_TASK_TIMEOUT: 3h`, `ABANDONED_JOB_TIMEOUT: 24h`) y explicar la lógica en el README o en una nueva sección de estrategias.
- [ ] Revisar recursos requests/limits basado en monitoreo real de uso (CPU, RAM) bajo cargas representativas para evitar throttling o OOMKill en trabajos pesados.
- [ ] Implementar estrategia de garbage collection para imágenes, contenedores y volúmenes Docker no utilizados (por ejemplo, sidecar cron o configuración interna del runner).
- [ ] Monitorear y ajustar tamaño del PVC de datos (actualmente 1Gi) según uso observado; aumentar si se acerca al límite.
- [ ] Completar los manifiestos de observabilidad (PodScrape, VMScrape, AlertRule) que actualmente están vacíos, siguiendo la estrategia descrita en el README (logs a Loki, métricas de Forgejo).
- [ ] Agregar alertas específicas para caídas del runner, crash loops y alta tasa de fallos de jobs.
- [ ] Alinear la documentación de observabilidad con lo que realmente se implementa: si los manifiestos quedan vacíos, actualizar el README para reflejar el estado actual y evitar brechas entre lo documentado y lo desplegado.

El usuario autoriza explícitamente el paso a "in_progress" antes de comenzar cualquier trabajo en una tarea.
Ninguna tarea se marca como "done" hasta que se verifica su outcome y checks fueron observados.