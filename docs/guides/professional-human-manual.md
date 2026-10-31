# Professional Human Manual — guía de uso (humano + agente al lado)

**Status:** doctrina. **Audiencia:** vos (humano) con el agente guiando paso a paso.
**Privacidad:** roles en git, valores reales solo en Obsidian. Ninguna dirección ni secreto acá.
**Companion:** `docs/guides/pimalaya-ops.md` (router técnico), `docs/guides/email-strategy.md`,
`docs/research/professional-infra-curated-context.md`, ODD `odd/tasks/professional-infra.md`.
**Boundary global:** el agente guía, vos ejecutás. Cero deletes, moves, sends, clicks de
unsubscribe o submits sin tu confirmación explícita por ítem.

## Cómo usar esta guía

1. Vos preguntás ("quiero limpiar newsletters", "quiero postularme en GetOnBoard").
2. El agente te dice la sección, el comando o click exacto, y qué verificar.
3. Vos confirmás cada acción mutante antes de que se ejecute.

## Himalaya CLI (triage y batch, read-only por defecto)

```bash
himalaya mailbox list                      # ver buzones
himalaya envelope list -m inbox --json     # snapshot (agrupar por From en local)
himalaya envelope search from <remitente> -m inbox --json   # volumen por newsletter
himalaya message read <id> -m inbox        # ver headers (List-Unsubscribe) + cuerpo
```

- Cada invocación cuesta ~1.7s (stateless TCP+TLS+SASL): bachear y preferir `--json`.
- Secretos vía `pass` + gpg-agent (`password.command`); verificar por byte-count/exit-code.
- Mutantes (`flag add`, `message move/copy/delete`, `message compose --send`) solo con tu OK.

## Betterbird (UI local: acción 1:1)

- Perfiles IMAP para daily (Disroot directo); Proton por web (sin Bridge, ROI negativo).
- 1-click unsubscribe (RFC 8058) y mailto-unsub: click por click, nada scripteado.
- Filtros para newsletters ya limpiadas; spam de recruiters se revisa, no se auto-borra.

## Newsletter lane (triage CLI → unsub UI)

1. CLI: snapshot → agrupar por From → volumen por remitente → samplear 1–2 con
   `message read` (anotar mecanismo: 1-click / mailto / ninguno).
2. Tabla: remitente → count → mecanismo → acción recomendada. STOP.
3. Con tu confirmación: unsub 1:1 en Betterbird; moves/deletes bulk solo tras tu OK.

## LinkedIn (perfil + búsqueda + apply asistido)

- Perfil: título con stack (k8s/GitOps/homelab), links a `aner-dev/athanor` y los 2 repos
  data (Completed vs Paused-pivoted-to-platform), sin dirección en claro.
- Búsquedas guardadas (junior/intern/trainee DevOps/SRE/platform, remoto LATAM primero).
- Easy Apply vs Apply externo: el agente prepara el dry-run (qué pide, qué adjunta);
  vos submitís. Cada apply se registra en el tracker.
- Nunca: auto-apply autónomo, credenciales en repo, `li_at` fuera de `pass`.
- **Saved-list (limpieza una vez, vos en web + agente por CLI):** en LinkedIn
  web → Jobs → Saved, abrí cada save y copiame el ID de la URL
  (`jobs/view/<id>`); yo hago triage (`jobs get` en loop, máx 30/día,
  filtro remoto-real/EOR/`applyMethod`); lo que no sirve lo desguardás
  (unsave) vos en web. Regla: `location:<país>` sin "remote/EOR/contractor"
  explícito se asume in-country hasta que el CLI pruebe lo contrario.

## GetOnBoard / Wellfound / Torre (tableros)

- Perfil completo + alertas por rol; aplicar directo en cada tablero.
- Anti-scam: desconfiar de agencias sin web, pedidos de dinero o "test" con acceso a
  cuentas; verificar dominio del mail del recruiter.
- Torre: señal nicho, volumen bajo para infra junior — lane 3, no principal.

## Workana / Upwork (lane freelance 2, fixed primero)

- Solo con deliverables scropeados (p. ej. "despliego X en k8s con CI verde por $Y").
- Sin historial no competir por precio contra seniors: paquetes chicos, reviews primero.
- Comisiones y fees se descuentan del neto antes de aceptar (ver prior T6 a re-verificar).

## Tracker (`aplicaciones.csv` en Obsidian, nunca en git)

Columnas: fecha, empresa, plataforma, rol, estado (dry-run/aplicado/entrevista/rechazo),
link, notas. El agente lo lee para darte el resumen semanal; no inventa filas.

## EOR / rieles de cobro (resumen operativo, detalle en fiscal)

- EOR (Deel/Remote/Ontop) = empleo formal en AR por cuenta del cliente.
- Contractor = vos facturás E y cobrás a tu cuenta USD (ver guía fiscal).
- Antes de firmar: ¿EOR o directo? ¿exige factura? ¿acepta stablecoin o solo fiat?
  ¿quién absorbe fees?
