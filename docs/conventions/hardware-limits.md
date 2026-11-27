# Límites de Hardware del Nodo Homelab

## Propósito
Documentar las especificaciones físicas del nodo único y proporcionar directrices seguras para configurar `resources.requests` y `resources.limits` en workloads de Kubernetes, evitando sobrecompromiso que pueda afectar la estabilidad del clúster.

## Especificaciones de Hardware
| Componente | Detalle |
|------------|---------|
| **Motherboard** | MSI B550M PRO-VDH (sin WiFi) |
| **CPU** | AMD Ryzen 5 5600GT (6 núcleos / 12 hilos, frecuencia base 3.6 GHz, boost hasta 4.4 GHz) |
| **RAM** | 32 GB DDR4 dual-channel (2x16 GB) @ 3200 MHz — **27 GiB usables**: el carve-out UMA de la iGPU retiene 2–4 GB |
| **Almacenamiento Primario** | SSD NVMe Verbatim 1 TB |
| **GPU** | **AMD Radeon Vega 7 integrada** (Cezanne, 7 CU, ~1,7 TFLOPS FP32, ~51,2 GB/s de ancho de banda compartido). GPU dedicada: ninguna |
| **Sistema Operativo del Nodo** | Optimizado para K3s (detección automática de rancher/k3s) |

## Reservas del Sistema (No Negociables)
Para garantizar la estabilidad del nodo y los componentes críticos de Kubernetes, se reservan los siguientes recursos **de forma permanente**:

| Recurso | Cantidad | Justificación |
|---------|----------|---------------|
| **CPU** | 2 núcleos (4 hilos) | - kubelet y contenedores de sistema (coredns, local-path-provisioner, metrics-server)<br>- Sobrecarga de hipervisor/Kernel en cargas mixtas<br>- Headroom para picos inesperados de agentes de nodo |
| **Memoria** | 4 GB | - kubelet, cniserver, y pauseforCNI<br>- Caché de sistema y buffers<br>- Espacio para logs de sistema y journalctl<br>- Reserva para operaciones de almacenamiento (CSI snapshots, etc.) |

> **Nota sobre la GPU**: la iGPU es real y consume RAM del sistema vía carve-out UMA (BIOS, 2–4 GB). No hay passthrough ni GPU dedicada, así que **ningún workload del cluster puede pedir `nvidia.com/gpu` ni equivalente**: la iGPU es del host, no del clúster. Pero sí cuenta contra el presupuesto de memoria del nodo, y hasta 2026-11 esta tabla la declaraba inexistente. Análisis de su capacidad real: `docs/research/games-hardware-viability.md` §1.

> **Nota**: Estas reservas son conservadoras y basadas en observación de un nodo K3s idle en este hardware específico. Se revisarán si se añaden componentes de sistema adicionales (ej.: Istio, Falco, o operadores pesados).

## Recursos Disponibles para Workloads
| Recurso | Total del Nodo | Menos Reservas del Sistema | Disponible para Workloads |
|---------|----------------|----------------------------|---------------------------|
| **CPU** | 12 hilos | 4 hilos (reservados) | **≤ 8 hilos** (equivalente a 8000m) |
| **Memoria** | 32 GB | 4 GB (reservados) | **≤ 28 GB** |

## Directrices para Configuración de Resources
Estas son reglas de arranque seguras. Ajuste basado en métricas reales de uso (via VictoriaMetrics/Loki) después de despliegue inicial.

### Principio General
- **Requests**: Deben reflejar el uso promedio sostenido + buffer para variabilidad corta.
- **Limits**: Deben prevenir que un workload afecte a otros, pero no ser tan altos que permitan sobrecompromiso del nodo.
- **Nunca exceder** el 100% de los recursos disponibles por workload aislado (evita que un solo pod agote el nodo).

### Tamaños de Workload Sugeridos
| Categoría | Requests CPU | Requests Memory | Limits CPU | Limits Memory | Casos de Uso Típicos |
|-----------|--------------|-----------------|------------|---------------|----------------------|
| **Nano** | 50m | 64Mi | 100m | 128Mi | Sidecars, initContainers, tareas esporádicas |
| **Pequeño** | 200m | 256Mi | 500m | 512Mi | La mayoría de apps (Forgejo Runner, Atlassian, servicios web ligeros) |
| **Mediano** | 500m | 512Mi | 1000m | 1024Mi | Bases de datos pequeñas, caches, workers de cola moderada |
| **Grande** | 1000m | 1024Mi | 2000m | 2048Mi | Workers de CI pesados, análisis de datos, transcoding (usar con extrema precaución) |
| **Máximo Seguro** | 4000m | 14GB | 6000m | 16GB | Solo para workloads que se sabe que consumen muchos recursos y se ejecutan en horarios de baja carga (ej.: backups nocturnos) |

### Agentes de nodo (DaemonSet) — dimensión distinta

Los agentes que corren **uno por nodo** (`cilium`, `cilium-envoy`, un futuro
agente de runtime security) no entran en la tabla de arriba: la tabla está
dimensionada "por aplicación" y estos se dimensionan **por nodo**. Dos reglas
propias:

- El request debe cubrir el **uso sostenido en reposo**, no un pico de
  compilación/flush de políticas; el limit absorbe el pico. Si el limit es
  demasiado ajustado, el agente se reinicia justo cuando más se lo necesita —
  durante un incidente.
- Los mapas eBPF (per-CPU) escalan con la cantidad de **hilos** del nodo. En un
  nodo de 12 hilos el footprint es chico; el problema de memoria por mapas se
  documenta a partir de nodos de 32–128 CPUs (ver `cilium/tetragon#4394`), no acá.

Referencia medida para un agente eBPF de observabilidad tipo Tetragon (nodo de
12 hilos, pocas políticas activas): **~5–10m CPU en reposo, hasta ~180m con
políticas de tracing activas, y ~95–280MiB de RSS** según la fuente y la carga.
Encaja en la categoría **Pequeño** cuando se declara explícitamente (el chart de
Tetragon trae `resources: {}` — sin requests ni limits — así que declararlos es
obligatorio, no opcional). Fuentes: `safeguard.sh` (EKS, 24 TracingPolicies,
180m/280MiB), benchmark Dedico (120 pods, 3 policies, 45m/95MiB),
`tetragon#4394` (escalado por CPU), valores del chart oficial.

### Cálculo de Ejemplo (Forgejo Runner, capacity=2)
- Disponible para workloads: 8 hilos CPU, 28 GB RAM
- Runner es un daemon de CI con capacity=2 (dos jobs a la vez)
- Uso observado del daemon: ~50-150m CPU promedio, ~100-200MB RAM estable (capacity=1); con capacity=2 el overhead propio crece de forma modesta (un loop de polling extra, no 2x)
- Rationale clave: los jobs NO corren adentro del pod — se ejecutan vía socket podman del host (`DOCKER_HOST` + `hostPath` en el HelmRelease), fuera del cgroup del runner. Los `resources` del pod acotan solo al daemon Go, nunca le dan más RAM a los jobs. Reservar de más (ej. 2G) solo resta capacidad scheduleable sin beneficio.
- **Aplicación de directrices** (interpolación Pequeño→Mediano, justificada por el loop extra):
  - Requests: 300m CPU (3.75% de 8000m), 384Mi RAM (~1.3% de 28GB) → **Conservador, deja espacio para muchos otros workloads**
  - Limits: 1000m CPU (12.5% de 8000m), 768Mi RAM (~2.7% de 28GB) → **Permite picos del daemon sin afectar nodo; los jobs pesados se miden en el host, no acá**
- Revisar con métricas reales tras 48h estables antes de considerar capacity=3.

### Ajuste Basado en Métricas
Después de 48 horas de operación estable:
1. **Requests**: Ajustar al `promedio_uso_cpu` + 20% buffer (para picos cortos)  
   Ej.: Si promedio es 120m → requests = 120m * 1.2 = 144m → redondear a 150m
2. **Limits**: Ajustar al `p95_uso_cpu` + 30% buffer (para evitar throttling crónico)  
   Ej.: Si p95 es 400m → limits = 400m * 1.3 = 520m → redondear a 500m o 600m según holgura disponible
3. **Memoria**: Usar `max_uso_memoria` + 50% buffer (los leaks de memoria son más peligrosos que los de CPU)  
   Ej.: Si pico observado es 300Mi → limits = 300Mi * 1.5 = 450Mi → redondear a 512Mi

## Integración con GitOps
- Al definir resources en HelmRelease o Kustomization, añada un comentario que referencia esta guía:
  ```yaml
  resources:
    requests:
      cpu: 200m   # Ver docs/conventions/hardware-limits.md: carga pequeña, 2.5% de CPU disponible
      memory: 256Mi # Ver docs/conventions/hardware-limits.md: <1% de RAM disponible
    limits:
      cpu: 500m   # Ver docs/conventions/hardware-limits.md: 6.25% de CPU disponible
      memory: 512Mi # Ver docs/conventions/hardware-limits.md: <2% de RAM disponible
  ```
- Este archivo debe considerarse fuente de verdad para cualquier nuevo despliegue. Si el hardware cambia (actualización de CPU/RAM), actualice este documento y revise todos los resources existentes.

## Límites Absolutos (No Sobrepasar Nunca)
Estos son límites de seguridad del nodo mismo:
- **CPU por workload**: Nunca > 6000m (75% de los 8 hilos disponibles)  
  *Razón: Un workload que consuma más del 75% puede hacer que el nodo quede inresponsive para el resto.*
- **Memoria por workload**: Nunca > 16GiB (más del 50% de los 28 GB disponibles)  
  *Razón: Evita swap excesivo y activación del OOMkiller en procesos críticos de nodo.*
- **Total de requests CPU**: Nunca > 7000m (87.5% de disponible)  
  *Razón: Deja headroom para escalado horizontal y picos simultáneos.*
- **Total de requests memoria**: Nunca > 24GB (85.7% de disponible)  
  *Razón: Similar al anterior; previene presión de memoria que desencadene evictions.*

> **Advertencia**: Sobrepasar estos límites absolutos riesgo de inestabilidad del nodo, incluyendo pero no limitado a: pods evicted, kubelet unhealthy, y necesidad de reinicio manual del nodo.

## Revisión y Mantenimiento
Este documento debe revisarse:
- Cualquier vez que se actualice el hardware del nodo (CPU, RAM, motherboard)
- Después de un incidente relacionado con recursos (OOMKilled, nodo throttled, etc.)
- Cada trimestre como parte de la higiene de documentación de infraestructura
- Cuando se añadan nuevos componentes de sistema que consuman recursos significativos (ej.: service mesh, seguridad, observabilidad avanzada)

**Última actualización**: 2026-10-08 - Basado en especificaciones proporcionadas por el usuario y observación empírica del nodo K3s en funcionamiento.