# Research: RSS domain taxonomy and config-as-code feed topology

Fecha: 2026-11-23. Estado: PROPUESTA — taxonomy operativa para poblar Miniflux desde intención humana expresada en lenguaje alto.
Origen: prompt del operador + cuatro scouts paralelos (destinos de documentación, tooling Miniflux/RSS, disponibilidad de feeds de las fuentes nombradas, taxonomy de dominios).

## 1. Objetivo

El operador no quiere buscar feeds uno por uno en sitios. Quiere declarar intención:

> política global y economía; eventos concretos tipo reunión Trump-Xi-Putin; cripto y tópicos económicos relevantes para un lector crítico; además un modo separado de anime/manga.

Este documento traduce esa intención a:

1. dominios de suscripción;
2. clases de fuentes dentro de cada dominio;
3. un modelo de configuración declarativa;
4. una decisión sobre interfaces separadas.

## 2. Taxonomy recomendada

| Dominio | Propósito | Tipos de fuente | Cadencia | Riesgo señal/ruido |
| --- | --- | --- | --- | --- |
| `breaking_events` | Confirmar hechos concretos rápido | Agencias, readouts oficiales, avisos de emergencia | Minutos-horas | Alto: rumor, duplicados, titulares cambiantes |
| `politics_diplomacy` | Comportamiento estatal, negociaciones, instituciones | Foreign ministries, jefes de Estado, parlamentos, UN | Horas-días | Medio: encuadre y propaganda |
| `macro_data_cb` | Evidencia de ciclo y política monetaria | Bancos centrales, agencias estadísticas, BIS/IMF/OECD | Días-meses | Bajo-medio: revisiones y mala lectura |
| `markets_fin_stability` | Tasas, FX, crédito, liquidez, plumbing | Curvas, operaciones de banco central, BIS/FSB | Intradía-días | Medio-alto: ruido de precio |
| `policy_regulation_law` | Reglas, enforcement, tribunales, estándares | SEC/CFTC, Federal Register, reguladores | Eventos | Bajo: volumen y legalese |
| `crypto_digital_assets` | Protocolo, mercado y regulación | Repos, advisories, reguladores, research on-chain | Continuo | Muy alto: scam y promo |
| `tech_ai_cyber` | Cambio tecnológico y riesgo operativo | Labs, estándares, CVE/CISA, arXiv | Días | Medio: hype de producto |
| `energy_climate_commodities` | Restricciones físicas de costo y oferta | EIA/IEA/OPEC/WMO, commodities | Días-meses | Medio: pronósticos y activismo |
| `society_demographics_health` | Trabajo, población, salud, educación | UN/OECD/WHO, estadísticas laborales | Meses-años | Bajo: cambios lentos |
| `anime_manga` | Modo cultural separado | ANN, MAL, publishers, release databases | Días-semanas | Medio: reposts, promo, spoilers |

Regla: `politics` y `macro` son el default del lector; `anime_manga` es un dominio de visita deliberada, no ruido del feed principal.

## 3. Cómo se informa un experto

Para un evento tipo Trump-Xi-Putin, el orden de evidencia no es “lo que dice un influencer”:

1. **Readouts oficiales** de los tres lados, con fecha y texto exacto.
2. **Confirmación de agencias** — Reuters/AP/AFP como reporting, no como prueba única.
3. **Interpretación nominal** — think tanks y analistas con nombre, fecha y método.
4. **Seguimiento de consecuencias** — sanciones, comunicados regulatorios, movimientos de mercado, votos legislativos.

En economía, un experto monitorea calendarios de releases, decisiones y minutas de bancos centrales, discursos, encuestas como SLOOS, curva de rendimientos, spreads de funding/crédito, CPI/payroll/PCE/PMI/comercio, consultas regulatorias y texto legal. Los timelines de influencers son disparadores de alerta, nunca evidencia.

## 4. Fuentes semilla por dominio

### `politics_diplomacy` y `breaking_events`

- US State Department RSS index: <https://www.state.gov/rss-feeds/>
- Kremlin feed en inglés: <http://en.kremlin.ru/events/all/feed>
- MFA China: no se encontró RSS oficial estable; tratar como page-watch, no como feed confirmado.
- CFR: <https://www.cfr.org/feed>
- PIIE: <https://www.piie.com/rss/update.xml>

Agencias tipo Reuters/AP son útiles, pero este scout no verificó un feed público estable; no agregar URLs no probadas.

### `macro_data_cb`

- Federal Reserve, catálogo: <https://www.federalreserve.gov/feeds/feeds.htm>
  - Monetary press: <https://www.federalreserve.gov/feeds/press_monetary.xml>
  - Speeches: <https://www.federalreserve.gov/feeds/speeches.xml>
  - Working papers: <https://www.federalreserve.gov/feeds/working_papers.xml>
  - SLOOS: <https://www.federalreserve.gov/feeds/sloos.xml>
- ECB catálogo: <https://www.ecb.europa.eu/home/html/rss.en.html>
- BLS: <https://www.bls.gov/feed/bls_latest.rss>
- BEA: <https://apps.bea.gov/rss/rss.xml>
- BIS: <https://www.bis.org/doclist/all_pressrels.rss>
- Eurostat: <https://ec.europa.eu/eurostat/api/dissemination/catalogue/rss/en/statistics-update.rss>

### `policy_regulation_law` y `crypto_digital_assets`

- SEC press releases: <https://www.sec.gov/news/pressreleases.rss>
- SEC crypto newsroom: <https://www.sec.gov/about/crypto-task-force/crypto-newsroom?page=0>
- Bitcoin Core: <https://bitcoincore.org/en/rss/>
- Ethereum Foundation blog: <https://blog.ethereum.org/feed.xml>

Criterio cripto:

- **Primario**: repositorios, releases con versión, advisories, specs BIP/EIP, reguladores con número de docket.
- **Research**: metodología fechada, datos declarados, conflictos de interés divulgados.
- **Cuarentena**: airdrops, price targets, “whales”, press releases pagas, promos de influencers. Sirven como pista, nunca como evidencia.

### `anime_manga`

- Anime News Network: <https://www.animenewsnetwork.com/news/rss.xml>
- MyAnimeList news: <https://myanimelist.net/rss/news.xml>
- Publishers: coverage irregular; VIZ no mostró RSS oficial, page-watch si hace falta.
- Reddit/RSSHub: opcional y frágil; no canonical.

### YouTube del operador

Feeds Atom de canal, verificados el 2026-11-23:

| Canal | Channel ID | Feed |
| --- | --- | --- |
| TOP DE IMPACTO | `UCmHv37aBniCJK0ihYmHDqAg` | `https://www.youtube.com/feeds/videos.xml?channel_id=UCmHv37aBniCJK0ihYmHDqAg` |
| Café Kyoto | `UC7ah60G8vVmj4S1bF3D5JlA` | `https://www.youtube.com/feeds/videos.xml?channel_id=UC7ah60G8vVmj4S1bF3D5JlA` |
| Rubén Gisbert | `UCkHR9m-tscD3ojD7_viIfTA` | `https://www.youtube.com/feeds/videos.xml?channel_id=UCkHR9m-tscD3ojD7_viIfTA` |

Caveat: endpoint de facto, no documentado como producto; entradas recientes, sin paging, fallos transitorios conocidos. Alternativas: RSSHub `/youtube/channel/<ID>`, Piped/Invidious, o poller propio con YouTube Data API.

`posdata.digital`: no se encontró feed oficial en los paths probados ni `<link rel="alternate">`. No inventar un path; requiere decisión de bridge/page-watch.

## 5. Modelo config-as-code

La lista de feeds es configuración. La UI es lector, no autoridad. Propuesta de forma declarativa:

```yaml
version: 1
categories:
  - id: politics_diplomacy
    title: Politics / Diplomacy
    hide_globally: false
  - id: macro_data_cb
    title: Macro & Central Banks
    hide_globally: false
  - id: anime_manga
    title: Anime / Manga
    hide_globally: true

feeds:
  - url: https://www.federalreserve.gov/feeds/press_monetary.xml
    title: Federal Reserve — Monetary Press
    category: macro_data_cb
    source_class: primary
    crawler: false
    enabled: true

  - url: https://www.youtube.com/feeds/videos.xml?channel_id=UCmHv37aBniCJK0ihYmHDqAg
    title: TOP DE IMPACTO
    category: politics_diplomacy
    source_class: commentary
    crawler: false
    enabled: true
```

`source_class` es metadata nuestra, no campo de Miniflux: sirve para auditoría y para decidir qué se considera evidencia.

### Comportamiento del reconcile

1. `POST /v1/categories` para categorías faltantes; resolver `title → category_id`.
2. `POST /v1/feeds` con `feed_url`, `category_id`, `title`, `crawler`, `disabled`.
3. Si la URL ya existe: actualizar título/categoría/crawler/disabled; no crear duplicados.
4. Nunca borrar entradas ni historial por diferencia de config: un feed sacado se marca `disabled`.
5. `GET /v1/export` como backup legible de la lista efectiva.

Un feed quitado del repo no desaparece silenciosamente: se desactiva y queda trazable.

## 6. Interfaces por dominio

Miniflux no tiene “modos” ni perfiles host-bound. Tiene una sola `BASE_URL`, usuarios, categorías y `hide_globally`.

Opciones, de menor a mayor separación:

1. **Una instancia, categorías**: barato, pero no es una interfaz separada de verdad.
2. **Una instancia, múltiples usuarios**: cada usuario tiene sus feeds/categorías; requiere mapear identidad externamente.
3. **Múltiples instancias**: `politics.athanor.local`, `anime.athanor.local`, cada una con `BASE_URL`, DB y OPML propios. Separación real, costo operativo mayor.
4. **Upstream feature**: una sola instancia con hostnames enlazados a perfil, `BASE_URL`, categorías visibles y tema. Eso es feature request a Miniflux, no configuración existente.

Sobre “web socket de RSS”: Miniflux hace polling y tiene webhooks **salientes** e integraciones ntfy/Matrix/Telegram. No se encontró WebSocket de entrada en la documentación oficial. Si se quiere push al navegador, hace falta otra capa.

## 7. Decisiones abiertas

- Si la SSOT será YAML propio u OPML canónico; recomendación: YAML + export OPML, porque OPML no expresa `source_class` ni `disabled` con la misma claridad.
- Si `anime_manga` vibe como categoría oculta en la misma instancia o como segunda instancia.
- Si se agrega un bridge self-hosted para `posdata.digital` o se deja fuera.
- Si se crea un skill `rss-feed-curator` para traducir intención humana a entradas YAML y explicarlas antes de aplicar.
