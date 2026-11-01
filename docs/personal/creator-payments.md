# Creator payments: middlemen, Takenos & crypto

Reference for the personal-brand monetization stack (P3 in
`odd/tasks/personal-site.md`). Verified 2026-11-01.

## El middleman, explicado sin jerga

Vos estás en Argentina. Tus compradores están en España, México, Colombia.
Ningún banco conecta esos dos mundos por default. Necesitás un intermediario
que haga tres trabajos: (1) cobrarle al comprador en su moneda/método,
(2) manejar impuestos de cada país, (3) girarte a tu banco en Argentina.

Hay dos especies:

- **Stripe**: es solo la terminal de cobro. Cobra por vos, pero los impuestos
  y el país los ponés vos — y Stripe NO acepta vendedores radicados en
  Argentina. Camino muerto por default.
- **Merchant of Record (MoR)** — Lemon Squeezy, Paddle, Gumroad, Polar, Dodo,
  Creem: ellos son *el vendedor legal*. Cobran (tarjeta, PayPal, métodos
  locales), pagan los impuestos de cada país, y te giran a Argentina dos
  veces por mes. A cambio se quedan ~5–10% todo incluido. Sí: "routée/proxiée
  mi dinero a mi cuenta ARG" es exactamente lo que hacen.

El comprador nunca se entera: ve un checkout, paga con su tarjeta, listo.

## Takenos: contenido, no embudo (veredicto 2026-11-01)

- Qué es: billetera USD para LATAM (10+ países, Argentina incluida), TakeCard
  Visa emitida en USA, programa de referidos (~USD 10–20 por referido según
  metas de depósito, código TakeTag). Verificado en help.takenos.com.
- Para qué sirve EN TU STACK: (a) tu tesorería personal como argentino que
  cobra y paga afuera; (b) un video "cómo pagar servicios en USD desde
  Argentina" — contenido genuinamente útil para tu audiencia, con afiliado
  transparente. Ese video convierte conocimiento financiero en marketing.
- Para qué NO sirve: como requisito de pago. Pedir KYC + app + depósito antes
  de cobrar mata la conversión y huele a esquema de referidos — veneno para
  un educador que vende confianza. Regla vigente: *el estudiante nunca hace
  trabajo para pagar*.

## Crypto: sí, como segunda vía (veredicto 2026-11-01)

- Tu audiencia (paga OpenRouter, tooling agéntico) YA tiene crypto, y en
  Argentina el USDT es casi moneda corriente por el cepo. Aceptarla suma
  conversión incremental, no la multiplica: la tarjeta convierte ~10x mejor
  como vía primaria.
- **BTCPay Server**: procesador open-source, self-hosteado, 0% fees, no
  custodial (los fondos van directo a tu wallet). BTC + Lightning + altcoins
  (incluye USDT en Liquid, Monero por plugin). Verificado en
  docs.btcpayserver.org. Es la opción on-brand: "mi checkout corre en mi
  cluster" es marketing para tu posicionamiento, no solo ahorro.
- Reglas: solo stablecoins + BTC (volatilidad la absorbe el comprador o no se
  acepta), y asesoría contable AR antes del primer cobro (crypto tributa;
  no improvisar).
- Secuencia: MoR con tarjeta desde el día uno de P3; BTCPay como vía
  secundaria cuando el volumen lo justifique, nunca como único checkout.

## Stack final (cuando G3 dispare P3)

Comprador → checkout MoR (tarjeta/local) + botón crypto (BTCPay) → payouts
quincenales a banco AR. Costo total ~5–10% en fiat, ~0% en crypto. Sin
cuentas que abrir, sin KYC del lado comprador, sin fricción.

## Considered and rejected: Hyperswitch (juspay, Rust, 45k stars)

Payment ORCHESTRATOR, not a processor, not a Merchant of Record
(docs.hyperswitch.io). Kills it three ways: (1) prerequisites demand YOUR
OWN processor/acquirer accounts — the exact thing Stripe denies AR sellers,
so it solves nothing for us; (2) zero tax/VAT handling — the main thing a
MoR buys; (3) self-hosting card flows puts PCI DSS scope on your cluster,
an audit burden that dwarfs any routing savings at ~100-member volume.
Smart-routing saves basis points that only matter at enterprise scale.
Revisit only if a different business ever needs multi-acquirer routing.
