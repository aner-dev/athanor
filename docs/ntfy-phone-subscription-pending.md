# PENDING (personal): suscribir el celu a los topics ntfy — una sola sesión batch

> Checklist personal del dueño. Estado: pendiente. Hacer todo junto en una sesión
> dedicada (no hay razón técnica para apurarlo: la prueba servidor de cada topic vale
> igual antes o después; un re-run de tráfico reproduce cualquier firing a demanda).

- Servidor: `https://ntfy.athanor.local` — usuario `phone` (solo lectura en los 4 topics).
- Token del usuario `phone`: tenerlo a mano al momento de la sesión (si no lo tenés,
  es el primer pendiente de la sesión; nunca va a git).

| # | Topic | Qué llega | Probado servidor |
|---|-------|-----------|------------------|
| 1 | `athanor-critical` | severity critical (phone-worthy en segundos) | pendiente |
| 2 | `athanor-system` | infra/sec/networking/storage (incl. `CiliumGatewayUpstreamConnectFail`, probado 2026-11-11: webhook 4/0) | servidor OK, falta eyeball |
| 3 | `athanor-services` | apps | pendiente |
| 4 | `athanor-flux` | reconciliación Flux | pendiente |

## Plan de la sesión batch (cuando la hagas)
1. Abrir la app ntfy, agregar servidor + usuario `phone`, suscribir los 4 topics.
2. Por cada topic: disparar o esperar un evento real y confirmar que vibra.
   Para `athanor-system`: pedir re-run del loop vs `echo-repro` (~8 min, sin mutación)
   y mirar llegar `CiliumGatewayUpstreamConnectFail` en vivo.
3. Tachar acá y borrar este archivo (o moverlo a done).
