# professional-infra — contexto curado (sesión 2026-10-31)

**Status:** living reference de la sesión ODD. Lo que acá está citado ya fue verificado o
marcado como supuesto; no re-debatir sin evidencia nueva.
**ODD:** `odd/tasks/professional-infra.md` (T0 done, T1–T8 open). **Privacidad:** roles en
git, valores reales solo en Obsidian (`email-strategy.md`, `pimalaya-ops.md`).

> Nada de este archivo contiene direcciones, secretos ni datos fiscales personales.
> Guía educativa general: validar todo con contador antes de facturar (escalas ARCA
> febrero/agosto por IPC, Com. BCRA vigentes al operar).

## Decisiones ya tomadas (no reabrir sin evidencia)

- **Un solo feature doc** (`professional-infra.md`, 9 tareas T0–T8).
- **Bridge pago: ROI negativo.** Proton = anchor inbound por web; daily en Disroot directo.
- **Vault contactos (Cardamum/Calendula+tcard/tcal): PARKED** por ROI bajo, regla ubi9.
- **Email en git: solo rol** hasta grant explícito (repo con remotos públicos; LinkedIn
  público ≠ git público).
- **mutt-wizard: PARKED** junto a Herald (ver `docs/research/mutt-wizard-analysis.md`).
- **LinkedIn oficial = solo partner-side** (Apply Connect/Easy Apply partnership). Vía
  candidate-side realista: Voyager no-oficial read-only primero, dry-run, submit con
  humano (ToS/ban risk).

## Las 3 vías reales (cobrar / emplearse)

1. **Contractor + Factura E (más común para dev):** CUIT → monotributo (o responsable si
   superás tope) → alta punto de venta exportación → Factura E (tipo 19, tasa 0% IVA) por
   cada cobro → cuenta USD propia a tu nombre → MiPyME con certificado vigente para
   exención de derechos de exportación. Rieles (Wise/Payoneer/Deel-Contractor/Bitso)
   mueven; lo que deja en regla es **banco argentino + factura**. Fuentes 2026: ARCA
   exportación-servicios, Contablix/ContaOnline factura-E, Com. BCRA A 8417 (abr-2026) +
   A 8481 (sep-2026): sin límite y sin pesificar, acreditando USD en 20 días hábiles +
   Factura E + declaración ARCA.
2. **EOR (Deel/Remote/Ontop):** te emplean formalmente en AR por cuenta del cliente.
   Más protegido (vacaciones/aportes), neto algo menor. Ideal si la empresa EU (p. ej.
   Lituania) quiere "emplearte" sin filial.
3. **Argentina local:** Factura C, mismo monotributo, punto de venta separado del E.

## Plan de implementación + aprendizaje + networking

- **Semana 1:** CUIT + monotributo + 1 consulta paga con contador + cuenta USD a tu
  nombre + carpeta de facturas.
- **Semana 2:** alta punto de venta E + 1 Factura E de prueba + MiPyME + riel
  (Wise/Payoneer) con monto chico.
- **Networking:** comunidades (GetOnBoard talent, grupos AR remoto, 1 webinar EOR),
  1 contador de exportadores de servicios, 1 plantilla contractor (alcance, moneda,
  fees, quién absorbe comisiones, IP, terminación).
- **Mantenimiento:** vencimientos ARCA, topes monotributo por recategorización, backup
  de facturas en RustFS.
- **Checkout contratar (4 preguntas antes de firmar):** ¿EOR o directo? ¿exige factura?
  ¿acepta stablecoin (USDT Polygon/BNB/Base = chains OWS permitidos) o solo fiat?
  ¿quién absorbe fees? Sin esto, toda recomendación es humo.

## Índice de la human guide (diseño aprobado, archivo pendiente)

`docs/guides/professional-human-manual.md` (a escribir con OK explícito): cómo usar esta
guía con el agente al lado; Himalaya CLI (verbos + costo 1.7s/call + `pass`); Betterbird
(1-click unsubscribe, perfiles Disroot vs Proton-web); newsletter lane (triage CLI → tabla
→ unsub 1:1); LinkedIn (perfil, búsquedas guardadas, Easy Apply vs externo, tracker
`aplicaciones.csv`); GetOnBoard/Wellfound/Torre/Workana/Upwork (perfil, alertas,
anti-scam); boundary cero-acciones-sin-confirmación.

## Scouts 2026-10-31 (qué es hallazgo vs prior)

- **Hallazgos:** GetOnBoard mejor fit AR/LATAM-remoto; Torre nicho bajo volumen; Otta
  absorbida por WTTJ (confianza media, endurecer con passages); Upwork fee 0–15%;
  Malt EU/vetted; geo fijo LATAM-remoto > USA-remoto > EU-onsite; freelance lane 2.
- **Priors a re-verificar:** mecánica Easy Apply LinkedIn, gate Toptal, fees Workana,
  detalles GetOnBoard (`getonbrd.com/how-it-works` 404 al momento).
