# T1.5 — Portfolio-gap: ¿el homelab solo convierte? (evaluación + 1 camino)

**Date:** 2026-10-31. **Status:** done (precios verificados hoy, resto evidencia
existente). **ODD:** `odd/tasks/professional-infra.md` T1.5 (enmienda
post-audit). **Pregunta:** con 0 experiencia y 1.452 aplicantes por posting
(T6), ¿qué evidencia complementaria maximiza conversión por dólar?

## Costos verificados (hechos)

| Evidencia | Costo directo | Estado |
|---|---|---|
| **CKA** (Certified Kubernetes Administrator, Linux Foundation) | **$445** examen-only (2 intentos + simuladores incluidos; promo Mega May $156 vencida, NO anclar) | Sin comprar |
| **Blog postmortems** (ruta `/writing`, TILs ya escritos) | **$0** (56 TILs existen; flagship DNS-black-hole curado en content-spec §2.3) | Sin publicar |
| **OSS contributions** (upstream: ej. himalaya#745 ya reportado) | **$0** (tiempo) | Esporádico |
| **Homelab operado** (lo que ya hay) | $0 marginal (hw hundido) | Vivo |

Fuente precio CKA: `training.linuxfoundation.org/certification/.../cka`
(verificado 2026-10-31; la hipótesis "u$d395" del coordinador quedó vieja).

## Análisis (corto)

- El homelab convierte contra tutoriales, NO contra 1.451 aplicantes con el
  mismo discurso. El filtro real es HR/ATS (papel) + 30s de recruiter (prueba).
- CKA ($445 ≈ 20–30% de UN mes entry $1.500–2.200) es el único papel que pasa
  el filtro HR para junior k8s. Pero con ingreso $0, gastarlo pre-ingreso es
  riesgo sin colchón.
- Blog ($0) ataca los 30s del recruiter: un postmortem real con timeline +
  root-cause es indistinguible de trabajo senior-junior y ningún competidor
  entry lo tiene. Esfuerzo: curar 3–4 TILs existentes, no escribir de cero.
- OSS ($0, lento): segunda derivada — sostiene, no convierte este trimestre.

## 1 camino recomendado (ordenado por costo/riesgo)

**Writeship → CKA:** (1) AHORA ($0): publicar 3–4 postmortems curados en
`/writing` (T9) + linkear 1 flagship en LinkedIn/About — diferenciación
inmediata sin gasto. (2) CKA ($445) SOLO con trigger: primer ingreso (fixed o
freelance-lane) o promo LF ≤$300 — nunca con caja $0. (3) OSS en background,
sin cuota. Si el blog no mueve aguja en 20+ applys (T6), re-evaluar CKA
anticipado como apuesta explícita, no como default.

## Checks T1.5

- [x] Costos con fuente (CKA $445 verificado; $0 writing/OSS con inventario).
- [x] 1 camino con trigger de pago (no gastar pre-ingreso por default).
