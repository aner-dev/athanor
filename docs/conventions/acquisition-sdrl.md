# SDRL — capa de drivers de fuente (contrato de adquisición)

Status: Active (`feat/sdrl-openbios-ingest`, base `forgejo/main@1d1e3195f`). Spec: `odd/tasks/sdrl-openbios-ingest.md` S2-S8.
Hermana de `docs/guides/rom-acquisition.md` (el motor que ya existía: registro de procedencia + manifiesto) y de `docs/guides/sdrl-ingest-pipeline.md` (topología de bytes, staging, perfiles de emulador).
Este documento define **forma**, no fuentes: ningún adaptador concreto, hash de firmware propietario ni ruta de material con copyright aparece acá. Sin MATERIAL secreto.

## 1. Qué es SDRL, y qué no

**SDRL** (*source driver resolver layer*) es la capa que convierte un pedido ("este título, esta plataforma") en **bytes con procedencia, ya verificados y en una ruta conocida**. El nombre es de esta lane y queda canónico para los dos documentos que lo usan; no está (todavía) en `docs/conventions/ubiquitous-language.md`.

No es un catálogo: no sabe qué existe, sabe cómo pedirlo. No es un buscador: no descubre fuentes, las ejecuta. No es un scraper de metadata: el enriquecimiento es una etapa posterior y de otro dueño (sub-función 7, §2, y `docs/guides/sdrl-ingest-pipeline.md` §5). Y **no es writer de la biblioteca**: en la pata juegos el único writer de `media/games` es el gestor DAT (`docs/adr/129-arr-stack-games-leg.md` §2). SDRL deja el artefacto en la zona de staging; la publicación la decide el contrato de la topología, no el driver.

La diferencia con `docs/guides/rom-acquisition.md` es de nivel, no de reemplazo: ese motor ya resolvió **procedencia** (`source_type` + `grantor`, campos opcionales que se escriben en el manifiesto), **manifiesto** (`manifest.jsonl` con `sha256`) y **conversión/verificación** (`scripts/ps1-ingest.sh`). SDRL es la capa de arriba: orquesta drivers, ordena el staging y emite la entrada de Enrichment. Duplicar ese catálogo o ese registro dentro del engine sería crear una segunda verdad de `ADMITTED`, y eso está prohibido explícitamente (S3).

## 2. Las siete sub-funciones

Un driver de fuente implementa **dos**; el engine implementa las otras cinco y ningún driver las re-implementa. La tabla es el contrato: si una sub-función no se puede ubicar acá, no es parte del engine.

| # | Sub-función | Entrada | Salida | Quién la cumple | Fallo observable |
|---|---|---|---|---|---|
| 1 | **`resolve`** | `query` (título, plataforma, pistas) | `Candidate[]` — **afirmaciones**, cero bytes | driver | lista vacía es un resultado válido, no un error |
| 2 | **`fetch`** | `Candidate` + `destination` (dir de cuarentena) | bytes en `destination` | driver | destino vacío o parcial; nunca "medio archivo promovido" |
| 3 | **`admit`** | `source_type` + `grantor` del `Candidate` (opcionales) | procedencia registrada + admisión por config (`enabled`) | **engine, delegando en `scripts/rom-acquire.py`** | fuente deshabilitada por config (exit 7); la ausencia de procedencia no es un fallo |
| 4 | **`verify`** | artefacto en staging | `verification`: hash propio + DAT/CHD cuando aplica | engine (delegando en `scripts/ps1-ingest.sh` / `chdman verify`) | `sha256` distinto del esperado ⇒ el artefacto no avanza de zona |
| 5 | **`promote`** | artefacto admitido y verificado | `copy2` a `verified/<platform>/` + `os.replace`, con relectura de `sha256`; import con `link(2)` cuando el origen sigue sembrando | engine | promoción no atómica, o copia 2× que deja huérfano al seed |
| 6 | **`record`** | artefacto + su procedencia | línea de `manifest.jsonl` (`sha256`, tamaño, `source_type`, `grantor`, `ref`, `origin_url`, `relpath`) | engine (mismo manifiesto del motor existente) | archivo sin línea de manifiesto = artefacto no admitido |
| 7 | **`enrichment`** | artefacto **post-admisión y post-verificación** | línea en `~/roms/enrichment/inbox.jsonl`, emitida por `promote` | engine | línea emitida sin `verification` OK ⇒ defecto, no caso borde |

Dos invariantes se leen de la tabla y no de la prosa:

- **La admisión es config y corre antes de `fetch`.** Una fuente cuya entrada del registry está `enabled: false` no produce bytes, así que no hay cuarentena que limpiar después. Ese orden es lo que hace que el corte sea barato y auditable, y no depende de los metadatos de ningún archivo.
- **`enrichment` es la última sub-función, nunca la primera.** Enriquecer antes de verificar produce metadata de un artefacto cuya identidad nadie probó: la metadata es caché, no autoridad (R2 de `docs/conventions/metadata-enrichment.md`).

## 3. Contrato `Candidate` / `Artifact`

```
SourceDriver.resolve(query) -> Candidate[]
SourceDriver.fetch(candidate, destination) -> Artifact
```

**`Candidate` es una afirmación** (todavía no hay bytes) y **`Artifact` es un hecho** (hay bytes, con hash y con procedencia registrada). La asimetría es deliberada: es la misma que separa "un tracker me ofreció algo" de "tengo el archivo y puedo probar de dónde salió".

| Campo de `Candidate` | Obligatorio | Qué transporta | Por qué |
|---|---|---|---|
| `platform` | sí | slug del reader (`psx`, `ps2`, `n64`, `gc`, `ps3`, `ps4`…) | el path es una clave, no una etiqueta (`docs/guides/arr-stack-topology.md` §Pata videojuegos) |
| `title` | sí | nombre humano del candidato | legible por el operador; no es identidad de registro |
| `source_type` | no | clase de origen, la misma del catálogo del motor existente | describe la procedencia; si falta, se registra la clase por defecto `manual` |
| `grantor` | no | quién otorgó el derecho sobre esos bytes, si el operador lo sabe | procedencia legible; si falta, se registra vacío y la admisión no cambia |
| `authorization_ref` | no | referencia de la concesión (licencia, ticket, recibo) | trazabilidad; se registra tal cual y nunca condiciona la admisión |
| `expected_hash` | no | `sha256` esperado | cuando existe, convierte `verify` en comparación y no en confianza |
| `origin_url` | no | de dónde saldría | procedencia; una URL **aportada**, el engine no busca |
| `notes` | no | texto libre del driver | diagnóstico, nunca autoridad |

| Campo de `Artifact` | Obligatorio | Qué transporta |
|---|---|---|
| `path` | sí | ruta absoluta **en la zona de staging** (nunca en `media/games`) |
| `sha256` | sí | hash medido después de escribir, no el declarado por la fuente |
| `size` | sí | bytes reales en disco |
| `platform` · `title` | sí | heredados del `Candidate`, sin reinterpretación |
| `source_type` · `grantor` | sí (el campo; el valor puede quedar en el defecto o vacío) | heredados **verbatim**: el engine no normaliza ni adivina la clase, y un campo sin declarar se registra con el defecto (`manual`) o vacío |
| `verification` | sí | resultado explícito (`hash`, `dat`, `chd`, o la combinación aplicada) |
| `fetched_at` | sí | timestamp UTC de la escritura |
| `manifest_ref` | sí | la línea de `manifest.jsonl` que lo registra |

Reglas del contrato, todas falsables:

1. **`fetch` no devuelve bytes por stdout ni en memoria.** Escribe en `destination` y devuelve el `Artifact` con el hash medido; un driver que devuelve un blob no es un driver.
2. **Un driver nunca escribe fuera de `destination`.** Ni en `verified/`, ni en `media/games`, ni en el `config` de un emulador.
3. **Un driver no decide admisión ni reescribe la procedencia.** Devuelve `Candidate[]` completo con la procedencia que conozca; la admisión es `enabled` en el registry, y un campo que el driver omite se registra con el defecto o vacío tal cual.
4. **Agregar un driver no toca el engine.** Si un driver nuevo obliga a editar las sub-funciones 3-7, el contrato está mal, no el driver.
5. **`Artifact` sin `verification` no existe** como valor: un `fetch` que terminó pero no se verificó produce un archivo en cuarentena, no un `Artifact`.

## 4. El registro de procedencia no se duplica

`admit` está implementada **una sola vez**, en `scripts/rom-acquire.py`: el catálogo `ADMITTED` y el registro de `source_type` + `grantor` en el manifiesto son SSOT. El engine la invoca; no la re-escribe, no la amplía, no la "mejora" en una rama.

Consecuencia práctica: una clase nueva de origen **no** se agrega desde el engine. Se agrega al catálogo del motor existente (con su razón y su verificación) o no existe. Un engine con su propia tabla de clases sería la segunda autoridad sobre la misma pregunta — el defecto que el repo ya nombró para los manifiestos DAT.

Y lo que el catálogo **no** hace, por tener más capas o menos: no admite ni rechaza. `ADMITTED` describe clases de origen y la concesión que cada una implica; la admisión es de configuración — una fuente está en el camino porque su entrada del registry dice `enabled: true`, y por nada más. La única consecuencia ejecutable de esa config es exit 7 (`SourceDisabled`): una fuente deshabilitada no produce bytes.

## 5. ROMarr: referencia de diseño, nunca dependencia

ROMarr (`github.com/BlizzHacker/romarr`, MIT, `ghcr.io/blizzhacker/romarr`) es el gestor de adquisición self-hosted del ecosistema **RomM** que se toma como referencia viva. De él sobrevive **la forma**, no el servicio: **ROMarr nunca es una dependencia del engine, nunca corre en el camino de adquisición y nunca escribe `media/games`.** Si mañana desaparece, el pipeline no cambia una línea.

Su predecesor en ese lugar fue **Gamarr**, evaluado el 2026-11-18 y **descartado**: proyecto mono-autor con credenciales de qBittorrent en el contenedor y una superficie más débil que la del reemplazo. **Gamarr nunca se integró**, así que no hubo código que retirar — sólo doctrina que re-apuntar. `docs/research/gamarr-evaluation.md` queda como registro histórico de por qué se rechazó ese primer candidato, no como referencia vigente.

ROMarr **ya tiene resultados de sandbox** (`docs/research/romarr-evaluation.md`): arranque offline limpio, semillas intactas, library scan de `/roms`, auth y superficie sin versión medidas; el import por API era una afirmación retractada y la superficie `/api/v1/...` sigue sin medir. Lo de abajo sigue siendo lectura de su proyecto, no una medición nueva: la forma se conserva, el comportamiento medido está en ese documento.

Piezas de ROMarr y la sub-función de §2 que informa cada una:

| Pieza de ROMarr | Qué aporta | Sub-función de §2 que informa |
|---|---|---|
| **Registry de fuentes** — plugins de ROM Hub + config de `sources` | declara qué fuentes existen y cuáles están activas | 1 `resolve`; la admisión sigue siendo del engine por `enabled` (§4), y el registry es sólo el lugar donde esa config vive |
| **Cliente de búsqueda** — *interactive search* con scores y razones | devuelve candidatos ya ordenados, cada uno con su porqué | 1 `resolve`: la forma `resolve -> Candidate[]`, con la razón visible |
| **Parser de listings** — source plugins | convierte la página/API de una fuente en entradas | 1 `resolve` (afirmaciones) y 2 `fetch` (de dónde saldrían los bytes), nunca bytes por stdout |
| **Resolver de transporte** — clientes torrent/NZB/Usenet con NNTP embebido | materializa la descarga sin integrar un cliente aparte | 2 `fetch`: el transporte es una pieza distinta del descubrimiento |
| **Scoring** — scores y razones de la búsqueda interactiva | prioriza candidatos por calidad de match | 1 `resolve`; **no** admite: ordenar no es admitir, y la admisión sigue siendo `enabled` (§4) |
| **Handoff** — cola + download clients | entrega la decisión a quien baja | 2 `fetch`: el corte explícito entre decidir y bajar |
| **Import & organize** — import + `IMPORT_MODE` (`hardlink`\|`move`) | deja el artefacto en la biblioteca | 5 `promote`: sólo `hardlink` es admisible para lo que sigue sembrando (§4 de `docs/guides/sdrl-ingest-pipeline.md`) |

Lo que se rechaza explícitamente, con su razón:

| Lo que se rechaza | Por qué |
|---|---|
| Apuntar su biblioteca a `media/games` | segundo writer: ADR-129 §2 nombra al gestor DAT como escritor único. La biblioteca de ROMarr apunta a su propio directorio o a `verified/`, nunca al corpus publicado |
| Tomar su verificación por DAT (igir) como la nuestra | `verify` es sub-función del engine: un DAT de tercero no reemplaza el registro de procedencia ni el manifiesto, y duplicarlo crea la segunda verdad que §4 prohíbe |
| Adoptarlo como dependencia del camino de adquisición | el contrato tiene que cerrar con un adaptador fixture; una dependencia externa lo vuelve no verificable sin servicio |
| Habilitar fuentes de fábrica sin leerlas | la lección sigue vigente: un registry de fábrica es una configuración concreta, no neutralidad (`gamarr-evaluation.md` §3, §7) |

Dos lecciones de Gamarr que **siguen siendo verdad** y no dependen de qué proyecto ocupe el lugar:

1. **`hardlink` para lo que sigue sembrando.** `IMPORT_MODE=move` corta el seeding y deja al seed huérfano **sin error**: el modo de fallo es silencio (`gamarr-evaluation.md` §6, colisión 5). Por eso el pipeline lo hardcodea como regla en vez de ofrecerlo como variable, y por eso una herramienta que expone los dos modos se usa en uno solo.
2. **El registry es la pieza reusable.** Un registry de fuentes + un `search` que devuelve candidatos es exactamente la forma `resolve -> Candidate[]`; el transporte es otra pieza. Lo demostró Gamarr y ROMarr lo repite con más superficie.

La línea que hace útil la referencia: **ROMarr demuestra que el shape escala a un gestor real y que el registry es la pieza reusable.** Lo que no aporta es la procedencia: la clase de origen y el grantor son nuestros, se registran en el manifiesto y ninguna guía exige uno para admitir.

La habilitación concreta es del operador: [ROMarr source policy](romarr-source-policy.md) y el catálogo de T4 que consume el selector de T5.

Y no se hereda su configuración de fábrica: la lista de fuentes habilitadas se lee antes de arrancar, nunca después.

## 6. Lo que este contrato no decide: la bytes source

Este documento **termina en el punto de decisión** y no lo cruza. El engine queda completo, ejecutable y verificable con:

- un adaptador de **firmware** (`author_license` / OpenBIOS MIT) que ejercita `resolve` → `fetch` → `admit` → `verify` con bytes legales y verificables, sin un solo ROM comercial; `promote`/`enrichment` quedan para bytes de juego, y
- los tests sintéticos de `tests/scripts/` (archivos generados, sin contenido con copyright).

**La fuente concreta de bytes de juego no está decidida acá y no hace falta que lo esté.** Qué adaptador real existe para PS1/PS2/N64/GC/PS3, y con qué grantor, es una decisión posterior con su propia evidencia (research read-only en T4, decisión del operador después).

La consecuencia de paralelismo es la que pidió el operador (S1, S8) y es esta, sin ambigüedad:

> **Los adaptadores reales de bytes de juego dependen del *contrato*, no de la *infraestructura*.** Planeamiento, research y enumeración de fuentes pueden correr en paralelo con todo lo demás; lo único que espera al contrato es el código del adaptador, porque necesita la firma `resolve`/`fetch` y el shape de `Candidate`/`Artifact` que este documento fija.

Por eso la infraestructura (topología, staging, staging → `media/games`, staging → Enrichment, perfiles de emulador, `docs/guides/sdrl-ingest-pipeline.md`) se puede cerrar **antes** de saber de dónde vienen los juegos. Un pipeline que sólo se probó con la fuente final es un pipeline que nunca se probó por partes.

## 7. Cómo se verifica que el contrato se sostiene

Comprobaciones baratas, cada una falsable, sin red y sin material con copyright:

- **Un driver de prueba (fixture) ejecuta el ciclo completo** y produce: archivo en `verified/`, línea en `manifest.jsonl`, línea en `~/roms/enrichment/inbox.jsonl`. Si falta una de las tres, el contrato no se cumplió.
- **Un driver que devuelve `source_type` vacío no produce rechazo**: la línea del manifiesto queda con la clase por defecto (`manual`) y el artefacto sigue el camino normal. La admisión no se lee en los metadatos, se lee en `enabled` del registry.
- **Re-correr el mismo `fetch`/`promote` no duplica** la línea de `inbox.jsonl` (idempotencia por `sha256+platform`; R5 + "el enriquecimiento es idempotente", `metadata-enrichment.md` §5).
- **Ningún archivo de los tests vive en el repo ni en `~/roms`**: todo scratch bajo `mktemp -d`.
- **`git status --short` limpio** después de un ciclo completo: el engine no escribe en el working tree.

## 8. Referencias

- `docs/guides/rom-acquisition.md` — el motor existente: registro de procedencia, manifiesto, códigos de salida, adaptadores.
- `docs/guides/sdrl-ingest-pipeline.md` — topología de bytes, un solo writer, seeding por hardlink, handoff a Enrichment, perfiles de emulador.
- `docs/conventions/metadata-enrichment.md` — P0/P1, R2 (caché vs activo), R5 (procedencia), idempotencia.
- `docs/research/romarr-evaluation.md` — la referencia viva de §5: esqueleto y protocolo de la evaluación en sandbox (**pendiente**, sin resultados).
- `docs/research/gamarr-evaluation.md` — histórico: por qué se rechazó el primer candidato (mono-autor, superficie más débil) y de dónde salen las dos lecciones que sobreviven.
- `docs/adr/129-arr-stack-games-leg.md` — escritor único y RomM como consumer RO.
- `docs/guides/arr-stack-topology.md` §Pata videojuegos — dónde viven los bytes y por qué BIOS/firmware no son media.
- `.agents/skills/arr-games/SKILL.md` — el *how* ejecutable de la pata juegos; no reemplaza este contrato.
