# Guía fiscal/profesional AR + exterior (educativa, no asesoramiento)

**Status:** referencia viva 2026-10-31. **Fuentes primarias:** ARCA (exportación de
servicios, facturación régimen general), Com. BCRA A 8417 (abr-2026) + A 8481 (sep-2026),
guías ContaOnline/Contablix/FactureAr 2026, Wise/Deel 2026.
**Aviso:** no soy contador ni abogado. Escalas ARCA se actualizan febrero/agosto por IPC;
normas BCRA cambian. Validar con profesional antes de facturar o mover dinero.
**Privacidad:** cero datos personales acá; tu CUIT, cuentas y montos viven en Obsidian.

## Concepto base

Exportación de servicios = prestación realizada en AR, sin relación de dependencia, cuyo
uso económico es en el exterior. Se documenta con **Factura E** (tipo 19 ARCA), tasa 0%
IVA. Lo exportado **suma al tope del monotributo** (cat. K ~$108M anuales desde feb-2026;
verificar vigente a la fecha de operar). Con certificado MiPyME vigente: exención de
derechos de exportación de servicios.

## Cobro en dólares (régimen 2026)

Persona humana: sin límite de monto y **sin pesificar**, con 3 obligaciones —
**acreditar los USD en cuenta en USD a tu nombre en banco argentino dentro de los 20 días
hábiles**, **emitir Factura E** y **declarar ante ARCA**.

## Las 3 vías

### 1. Contractor + Factura E (la común para dev)

CUIT → monotributo (responsable inscripto si superás tope) → alta punto de venta
exportación → Factura E por cobro → cuenta USD propia → MiPyME vigente. Rieles
(Wise/Payoneer/Deel-Contractor/Bitso) mueven el dinero; lo que deja en regla es
**banco + factura**. Tener cuenta o tarjeta afuera no exime de facturar/declarar si sos
residente fiscal — ninguna vía "para que no te saquen impuestos" es recomendable sin
contador; eso sería evasión y el costo supera al ahorro.

### 2. EOR: Deel / Remote / Ontop

Te emplean formalmente en AR por cuenta del cliente exterior. Más protegido (vacaciones,
aportes), neto algo menor. Ideal si la empresa (p. ej. Lituania/Eslovaquia) quiere
"emplearte" sin filial. El EOR retiene y aporta; vos recibís neto en USD.

### 3. Argentina local

Factura C, mismo monotributo, punto de venta separado del E. No mezclar comprobantes.

## Cripto como cobro (cuándo cierra)

Solo si el hirer lo acepta por contrato (empresas crypto-native o acuerdo contractor).
Tus chains habilitados en OWS son Polygon/BNB (USDT) y Base (USDC/x402). En empresa
tradicional EU esperá EOR/fiat. OWS es riel de gasto de infra, no recibo de sueldo.

## Plan de implementación (2 semanas)

- **Semana 1:** CUIT + monotributo + 1 consulta paga con contador de exportadores de
  servicios + cuenta USD a tu nombre + carpeta de facturas.
- **Semana 2:** alta punto de venta E + 1 Factura E de prueba + MiPyME + riel
  (Wise/Payoneer) con monto chico.
- **Mantenimiento:** vencimientos ARCA, topes por recategorización, backup de facturas
  en RustFS.

## Aprendizaje + networking

- 1 contador de freelancers exportadores (referencia, no tutoriales sueltos).
- 1 webinar/docs de un EOR (modelos EOR vs Contractor vs Payroll).
- Plantilla contractor propia: alcance, moneda, fees y quién los absorbe, IP,
  terminación, jurisdicción.
- Comunidades: GetOnBoard talent, grupos AR remoto.

## Checkout antes de firmar (4 preguntas)

1. ¿EOR o directo? 2. ¿Exige factura (E o local)? 3. ¿Fiat o acepta stablecoin?
2. ¿Quién absorbe fees y spread? Sin estas 4 respuestas, no firmes.
