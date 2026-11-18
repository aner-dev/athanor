# Factura E — estrategia de estudio (¿un tutorial de YouTube alcanza?)

**Date of research:** 2026-11-16.
**Status:** done (sin red: ningún link profundo ni video se afirma sin verificar;
los dominios oficiales se citan a nivel raíz y la navegación queda como paso humano).
**ODD:** `odd/tasks/economia-harness.md` T3 (S7).
**Pregunta:** ¿cómo se estudia la emisión de Factura E de exportación de servicios —
en qué orden, con qué evidencia de cierre, y qué tutorial sirve?
**Privacidad:** cero CUIT, cero montos, cero clientes. Roles y plantillas en el repo,
valores en el vault privado. Home de la doctrina: `docs/guides/professional-fiscal-ar.md`
(referencia educativa, v2026-10-31) y `.agents/skills/economia-contador/SKILL.md`.

## Respuesta corta

El portal es la autoridad; el tutorial sólo enseña dónde clickear. Orden:
**CUIT → punto de venta E → MiPyME → prueba real**. Cada paso se verifica en el
portal y se cita con fecha de lectura; ninguno se cierra mirando un video.

Este doc **no recomienda ningún video específico**: no se verificó ninguno en esta
sesión (sin red) y un video cambia de disponibilidad sin aviso. Lo que se documenta
es el **filtro** para elegir uno, que sobrevive al video.

## Paso 0 — antes de estudiar nada

Una consulta paga con un contador de exportadores de servicios. El objetivo del
estudio es llegar a esa consulta con **preguntas**, no con dudas: la consulta
resuelve lo que ningún tutorial puede resolver porque depende de tu situación
(régimen, tope, cómo llega el cobro). Preguntas para llevarle están en el
`Output Contract` de la skill.

## Orden de estudio (4 pasos, cada uno con evidencia de cierre)

| # | Paso | Qué se aprende | Evidencia de cierre | Trampa típica |
|---|---|---|---|---|
| 1 | **CUIT + clave fiscal** | identidad fiscal y **nivel de clave** suficiente para operar el portal | login OK y "mis datos" mostrando persona y domicilio | el nivel de clave se sube con validación adicional, no en el momento |
| 2 | **Punto de venta E** | alta de un PV de exportación y su uso en el Facturador | el PV aparece habilitado y el Facturador lo ofrece en el selector | reutilizar el PV de Factura C; el E no se comparte con el local |
| 3 | **MiPyME** | certificado vigente (de él depende la exención de derechos de exportación de servicios) | certificado emitido, guardado en vault, vencimiento en el calendario | certificado vencido sin que nadie lo note hasta la factura |
| 4 | **Prueba de punta a punta** | emitir, obtener **CAE**, archivar PDF y capturar el número | comprobante + CAE en `facturas/AAAA-MM/`, repetible sin mirar el tutorial | creer que hay "borrador": una emisión de prueba tiene efecto fiscal |

Detalle del paso 2: el nombre exacto del tipo de PV y la ruta del menú cambian con
el portal; se leen **en el portal, el día que se hace**, y se citan con esa fecha. No
se copian de un video ni de este doc.

Detalle del paso 4: antes de emitir la prueba, confirmar con el contador el importe
mínimo, el concepto de exportación de servicios y el camino de corrección (Nota de
Crédito E, no "anular"). El entorno de **homologación** existe para desarrolladores
(web services), no es el camino de una persona en el Facturador: no es una prueba
gratis.

## Criterios para elegir un tutorial de YouTube

Filtros duros — si falla uno, se descarta:

1. **2025 o posterior.** Escalas, topes y normas de cobro cambian por IPC y por
   comunicación del BCRA; un video de 2023 enseña otro régimen con otra UI.
2. **Caso = exportación de servicios / monotributo exportador.** No "facturación en
   general" ni Factura C: el PV E y el concepto son distintos y el error termina en
   Nota de Crédito.
3. **Se ve la pantalla real del Facturador**, con el selector de punto de venta y el
   CAE al final. Diagrama de pizarra o mockup animado: descartar.
4. **No vende la app.** Si es sponsor de un facturador SaaS o el CTA es "probá mi
   sistema", el procedimiento que muestra es el del producto, no el del portal.

Señales blandas — desempatan entre dos que pasan los duros:

- Duración suficiente para mostrar **al menos un error corregido en cámara**; los
  videos donde todo sale bien esconden los gates.
- Autor identificable con actividad contable AR (estudio/matrícula en la bio). En el
  repo se registra "autor con estudio", **nunca** sus datos personales.
- Comentarios recientes que corrigen el video: es donde aparece primero el cambio de
  normativa; y fecha de actualización visible.
- Subtítulos en español y descripción con el orden de pasos (sirve de índice).

Anti-criterios — descarte inmediato:

- "Cómo facturar sin estar inscripto", "cómo no pagar", monotributo sin acreditar los USD.
- Sólo la UI de una app, sin portal.
- Sin exportación de servicios, aunque el título diga "monotributo 2026".

## Dónde verificar (oficial; el video no es fuente)

Regla: **un link que no se abrió no se escribe como verificado.** Se citan los
dominios oficiales (estables) y los caminos profundos se resuelven navegando el
portal, anotando la fecha de lectura.

| Fuente | Entrada | Estado |
|---|---|---|
| ARCA (ex AFIP) | https://www.arca.gob.ar | dominio oficial vigente; si un tutorial manda a `afip.gob.ar`, está desactualizado |
| Monotributo / recategorización / vencimientos | catálogo de trámites del portal ARCA | entrar desde el portal; path profundo no verificado acá |
| Facturador / comprobantes en línea | portal ARCA (servicio de facturación) | ídem; el selector de PV es la prueba de que el PV E quedó bien |
| BCRA — régimen de cobro y acreditación | https://www.bcra.gob.ar | la comunicación aplicable está citada con fecha en `docs/guides/professional-fiscal-ar.md` |
| Registro MiPyME | portal de producción / argentina.gob.ar | verificar el nombre vigente del registro antes de citarlo |

## Riesgos de aprender sólo con videos

- **Norma vieja con UI nueva** (o al revés): el portal pasó de AFIP a ARCA y los
  videos viejos muestran rutas que ya no existen.
- **Camino feliz**: no muestran qué pasa si el cobro llega por un riel y no por banco,
  ni la acreditación dentro de los 20 días hábiles; ese es justo el paso que se
  incumple sin querer.
- **Confusión C/E**: comprobante mal emitido, corrección con Nota de Crédito y una
  explicación al cliente.
- **Secuestro por la app**: el procedimiento queda atado al producto que el video vende.

## Plan de 4 sesiones

| Sesión | Foco | Salida |
|---|---|---|
| 1 | Paso 0 + paso 1 (CUIT/clave) | preguntas escritas para el contador; login verificado |
| 2 | Paso 2 (PV E) con 1 tutorial que pase los filtros duros | PV habilitado y visto en el selector |
| 3 | Paso 3 (MiPyME) + paso 4 en seco (leer el formulario sin emitir) | vencimiento agendado; formulario entendido campo por campo |
| 4 | Paso 4 (prueba real) con el OK del contador | comprobante + CAE archivados y checklist de la skill corriendo |

## Qué NO cubre este doc

- No es asesoramiento ni interpretación de ley: cada regla se cita con fecha y se
  valida con un contador humano.
- No afirma ningún video ni canal específico (S7 queda como **filtro**, no como link).
- No cubre régimen general (responsable inscripto), EOR ni cobro en cripto.

## Checks T3

- [x] Orden CUIT → punto de venta E → MiPyME → prueba, con evidencia de cierre por paso.
- [x] Criterios de tutorial: 2025+, exportación de servicios, pantalla real del Facturador, no vende app.
- [x] Links oficiales a nivel dominio; ningún deep link ni video afirmado sin verificar.
- [x] Cero PII, cero montos, cero clientes.
