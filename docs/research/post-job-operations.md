# Post-job operations — checklist del día que firmás la oferta

**Trigger:** oferta firmada. Nada de este archivo se ejecuta antes: el alta de monotributo, el punto de venta E y la primera factura nacen acá, no antes.
**Status:** checklist vivo. Cada ítem se verifica en el portal y se cita con fecha; la skill `.agents/skills/economia-contador/SKILL.md` es el ejecutor mensual una vez que esto corre.
**Privacidad:** roles y plantillas en git; CUIT, montos, clientes y PDFs reales solo en `~/finances/facturas/` (ignorada por git) y el portal.

## Fase 0 — oferta firmada, antes del día 1 (no emite nada)

- [ ] **Checkout contratar (4 preguntas, por escrito):** ¿EOR o directo? ¿exige factura? ¿acepta stablecoin o solo fiat, y en qué red? ¿quién absorbe fees/comisiones? Sin esto, nada de abajo se decide.
- [ ] **1 consulta paga con contador de exportadores de servicios:** llevá las respuestas de arriba + `docs/research/factura-e-study-strategy.md` leído. Salís con categoría inicial, obra social e Ingresos Brutos según tu domicilio.
- [ ] **Banco sueldo:** con el riel de cobro ya sabido, fijá cuenta principal (topes por banco relevados en la rama feat/professional-infra, 2026-11-06, no presente en este worktree) y pedí por escrito costo de recepción internacional y tiempos de acreditación.
- [ ] **Vault listo:** `scripts/document-vault-init.sh ~/finances` (ya corrido 2026-11-17) + primer backup a `s3://athanor-backups/documents/`.

## Fase 1 — semana 1 (nace la vida fiscal)

1. **CUIT + clave fiscal** con nivel suficiente para operar el portal.
2. **Alta de monotributo** con la categoría del contador. Solo si sos contractor: en relación de dependencia argentina esto no existe.
3. **Punto de venta E** (exportación, separado del C local) + verificar que el Facturador lo ofrece.
4. **Certificado MiPyME** vigente (de él depende la exención de derechos de exportación de servicios) + vencimiento al calendario.
5. **Primera Factura E** con el OK del contador (importe mínimo, concepto, camino de corrección vía Nota de Crédito E). Archivá PDF + CAE en `~/finances/facturas/AAAA-MM/` + fila en `index.csv`.

Orden estricto: CUIT → PV E → MiPyME → prueba. Detalle y trampas en `docs/research/factura-e-study-strategy.md`.

## Fase 2 — mes 1 en adelante (rutina, la corre la skill)

- Vencimiento monotributo día 20, todos los meses.
- Acreditación de USD en banco argentino dentro de 20 días hábiles por cobro.
- Recategorización feb/ago contra la tabla ARCA del día.
- Backup mensual de `facturas/` a RustFS; restore drill una vez por año.

## Qué NO hacer antes de la oferta

- Alta de monotributo (costo mensual al pedo + posible categoría errada).
- Tarjeta de crédito (rechazo casi seguro sin ingresos; quema score).
- Comprar dólar oficial si vas a usar MEP en 90 días (bloqueo Com. A 8336).
- Emitir "factura de prueba" sin OK del contador (tiene efecto fiscal real).

## Referencias

- `.agents/skills/economia-contador/SKILL.md` — checklist mensual + boundaries.
- `docs/research/factura-e-study-strategy.md` — orden de estudio y filtro de tutoriales.
- `docs/research/document-management-alternatives.md` — por qué carpeta + toolkit (ADR-128).
- `docs/guides/professional-fiscal-ar.md` — referencia fiscal del repo.
