# Los videojuegos como superficie de aprendizaje polímata — referencia de enfoque

Estado: referencia activa de enfoque (2026-11-18; contrato de puente T5 añadido). Complementos: `docs/conventions/metadata-enrichment.md`, `docs/guides/arr-stack-intent.md`, `docs/guides/pkm-bridge-worked-example.md`. Este documento describe el sistema de aprendizaje previsto y lo compara con el intent de PANSOFÍA del PKM. No es una afirmación de despliegue ni un segundo glosario.

## 1. El punto ideal, precisado

Si los bytes ya están en el host bajo `~/roms` y DuckStation está instalado con su configuración aplicada, el punto ideal alcanzable es:

1. Abrir DuckStation en la workstation.
2. Cargar la imagen (por ejemplo una build legal de PS1 de Resident Evil 2).
3. Jugar, con BIOS, memory card y save-states leídos desde el directorio de configuración del emulador.

Ese es un **flujo manual local**, no un «botón de jugar» entre máquinas. El repo mantiene deliberadamente el cluster como plano de catálogo y estado, y la workstation como plano de renderer/display/input; no hay una UI única que lance un título en remoto (`docs/guides/arr-stack-games-enveloping.md:11,15`).

Lo que ocurre por debajo cuando arranca el juego:

- DuckStation lee OpenBIOS desde la configuración gestionada; el applier del host ya escribió 6 claves y dejó 3 sin cambios, sin deriva (`homelab.feat-sdrl-emu-as-code/odd/tasks/sdrl-emu-as-code.md:L3-L4`).
- La memory card y los save-states vienen de `~/.config/duckstation/`, nunca de `media/games` (`upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md`; `apps/media/romm/base/README.md:20,26`).
- La imagen ROM se carga por path; el DAT no ejecuta y no otorga nada: sólo identifica bytes.
- El techo de la iGPU es real, pero para PS1 el trabajo práctico es configuración e input, no cómputo crudo.

El smoke actual es 3/3 PASS, pero el boot corrió **sin imagen de disco**: prueba presencia de firmware, configuración aplicada y arranque limpio, no un boot real de juego (`homelab.feat-sdrl-emu-as-code/odd/tasks/sdrl-emu-as-code.md:L3-L4`). La brecha sigue declarada.

## 2. Costo de recurso y almacenamiento del ciclo de aprendizaje

| Ítem | Coste / clase | Evidencia |
|---|---|---|
| `romm-data` | **5 GiB**; contiene artwork y saves/save-states subidos; bytes irreemplazables | `apps/media/romm/base/README.md:20,26,107` |
| `romm-db-data` | **2 GiB**; caché renovable; una DB fallida se re-deriva | `apps/media/romm/base/README.md:23` |
| OpenBIOS | **524.288 bytes**, firma en el offset `0x78` | `upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md:110-119` |
| Fixture de restore | 3 archivos sintéticos (BIOS, memcard, save-state), ida y vuelta byte-idéntica | `upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md:101-105,133-137` |
| Save-states / BIOS / estado de app | **irreemplazables**: Retain + snapshots **y** S3 `athanor-vault` | `docs/adr/129-arr-stack-games-leg.md:97-101`; `docs/adr/131-longhorn-lifecycle-classes.md:57-60` |
| Media de biblioteca | sólo snapshots; readquirible por identidad | `docs/adr/129-arr-stack-games-leg.md:99-101` |
| Pool disponible hoy | **271 GiB**; un corpus de 400 GiB no entra | `docs/research/videogames-storage-budget.md:9-23` |
| Ahorro CHD/7z | explícitamente **sin medir** | `docs/research/videogames-storage-budget.md:138,210` |

Consecuencia práctica: el ciclo de aprendizaje es barato en bytes (las notas son texto) y caro en **estado garantizado**. Presupuestá el ciclo de vida de save/BIOS, no el archivo ROM.

## 3. El enfoque polímata / científico

El propósito no es jugar pasivamente. Es convertir cada título en una obra citable dentro de un sistema de aprendizaje de largo plazo, y conectar obras mediante autores, movimientos, técnicas y recepción.

### 3.1 Planos, reutilizados del protocolo agnóstico de dominio

| Plano | En esta lane | Dueño |
|---|---|---|
| **P0 identidad** | IGDB id (respaldo Wikidata), platform slug, identidad de lanzamiento | Biblioteca / catálogo |
| **P1 caché bibliográfica** | título, año, publisher/studio, carátula, plataforma, créditos que exponen los proveedores | Biblioteca / RomM |
| **P2 recepción** | OpenCritic/Metacritic; alquilada y revocable | Sin dueño |
| **P3 crítica** | lectura, argumento e interpretación humanos | Vault |
| **P4 recepción propia** | lo que el operador aprendió y concluyó | Vault |

La biblioteca posee P0+P1; el vault posee P3+P4; la biblioteca **nunca lee el vault** (`docs/guides/arr-stack-intent.md:19-27`; `docs/conventions/metadata-enrichment.md:22,48`). Esta asimetría es lo que impide que un library manager se rompa cuando se mueve el vault personal.

### 3.2 Campos de metadata necesarios para el grafo de autores

Ya definidos o disponibles: P0 IGDB id, P1 título/año/publisher/carátula/plataforma, P2 OpenCritic/Metacritic, P3 venues nombrados, P4 backlog (`docs/conventions/metadata-enrichment.md:62`; `docs/research/videogames-lane.md:59-60`; `apps/media/romm/base/README.md:66`).

Aún no definidos; son las adiciones que necesita el enfoque:

- `country_of_origin` — país y ubicación del estudio, con referencia de fuente.
- `soundtrack` — compositor(es), sello, año de lanzamiento, track list, con refs de identidad.
- `teams[]` — estudio, director, diseñador, programador, artista, con rol y ref de identidad.
- `people[]` — nodo de persona usado para conectar obras entre franquicias y géneros.
- `movement/technique` — p. ej. survival horror, cámara fija, tank controls, diseño procedural, con un MOC del vault como destino.

Los créditos individuales son un hueco conocido aguas arriba: IGDB expone `involved_companies` pero no entidad de persona; MobyGames tiene créditos por rol y musicales, pero es de pago (`docs/research/videogames-sources-index.md:51-55`). Por eso el grafo de personas es una **construcción del lado del vault**, alimentada por identidad P0/P1, no un campo que RomM inventa.

Ejemplo de la conexión prevista: una nota de una persona/directora que trabajó en Resident Evil 4, God of War III y Bioshock se convierte en nota atómica en el vault; cada nota de juego cita a esa persona por identidad, y los juegos no se leen entre sí. El ejemplo es ilustrativo e hipotético: el repo no afirma que esos tres títulos compartan creador.

### 3.3 Rol de IA

La IA puede ayudar en la parte *alquilada* del ciclo: proponer candidatos a crédito desde P0/P1, borrador de preguntas, construir un grafo entre títulos, personas y técnicas, y marcar contradicciones entre fuentes. No debe escribir P3/P4 como si fueran la crítica del operador. El invariante se mantiene: «La identidad se acuña y se posee. La recepción se alquila y se revoca. La crítica sólo es legible por humanos.» (`docs/conventions/metadata-enrichment.md:22`).

La frontera exacta está en `config/arr-stack/pkm/bridge-contract.toml`: la IA propone preguntas y candidatos **sólo desde P0/P1** y prepara una nota de staging con procedencia (`manifest.jsonl`: URL, fecha y sha256, según `docs/conventions/metadata-enrichment.md:48,52,106`); nunca autoriza ni redacta P3/P4, nunca escribe en el vault ni en el catálogo de la biblioteca, y nunca inventa una clave de identidad.

## 4. Comparación con PANSOFÍA / Learning Intent en el PKM

El término canónico es **PANSOFÍA**. «PanShia» no tiene aparición sustantiva en el vault; es una variante ortográfica, no un segundo concepto.

| Dimensión | Este enfoque de videojuegos | PANSOFÍA / Learning Intent en el PKM | Veredicto |
|---|---|---|---|
| Intención | La biblioteca existe para aprendizaje polímata de largo plazo, no para entretenimiento o acumulación (`docs/guides/arr-stack-intent.md:8`) | «aspirar a conocer de forma unificada la totalidad de lo real —de la ciencia al arte, filosofía y esoterismo incluidos— como una sola obra de aprendizaje de largo plazo» (`upstream:pkm/200 - memoria/SILO - pkm/glosario del vault.md:41-45`) | Alineado; videojuegos es una instancia de dominio, no un objetivo separado |
| Primera pregunta antes de archivar | ¿Esta título responde a una pregunta de aprendizaje? | «¿esto sirve a la `PANSOFÍA`?» y luego «¿cuál es su dominio?» (`upstream:pkm/AGENTS.md:22-25`) | Misma compuerta; la frase del repo es una especialización |
| Admisión | Una obra entra porque un dominio la va a citar, no porque sea buena (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:29`) | Misma fuente | La lane de videojuegos debe nombrar la nota citante antes de aceptar el título |
| Dirección del puente | El vault cita la biblioteca por identidad; la biblioteca nunca lee el vault (`docs/guides/arr-stack-intent.md:27`) | «La biblioteca nunca lee el vault» (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:38`) | Idéntico invariante |
| Dueñidad | Biblioteca P0+P1; vault P3+P4; P2 alquilado (`docs/conventions/metadata-enrichment.md:48`) | Cinco planos P0–P4 con la misma asimetría (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:46-55,63-69`) | Modelo idéntico |
| Grafo de autores | `people[]` + MOC en el vault; la biblioteca entrega sólo refs de identidad | Escalera `PANSOFÍA → dominio → silo → MOC → nota atómica` (`upstream:pkm/200 - memoria/SILO - pkm/glosario del vault.md:45`) | Consistente; las notas de persona son atómicas y los MOCs las organizan |
| Disciplina de almacenamiento | El costo es pregunta de compuerta; 271 GiB disponibles, ahorro CHD sin medir | «¿cuánto cuesta guardarlo?» y «¿cuánto cuesta leerlo?» son preguntas de compuerta (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:31-43`) | Consistente; el repo suma GiB concretos y clases de ciclo de vida |
| Frase Learning Intent | No hay término dedicado «Learning Intent» en el repo | Aparece sólo como frase literal del autor en `upstream:pkm/odd/tasks/lifeos-borrowing-verdict.md:106` | Tratarla como prosa, no como término canónico |

Deriva conocida: la nota del puente en el vault sigue diciendo que `docs/conventions/metadata-enrichment.md` no existe (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:95`). Eso fue cierto el 2026-11-17 y es falso ahora; el archivo existe. La reconciliación corresponde al vault más adelante; esta referencia no edita el vault.

## 5. Secuencia operativa cuando los bytes ya están en el host

1. Cargar la imagen manualmente en DuckStation; usar la BIOS y la configuración aplicadas. Es la única ruta actualmente probada para jugar.
2. Mantener saves y BIOS bajo la configuración del emulador, con el ciclo de vida irreemplazable: Retain + snapshots + S3 semanal.
3. Registrar los hechos P0/P1 en el catálogo/manifiesto: identidad, año, estudio, plataforma, fuente y sha256. No reescribir bytes de media para agregar metadata.
4. En el vault, crear o actualizar la nota atómica de la obra y citar la biblioteca por `igdb_id` (más `steam_appid` si es build de PC). Agregar las notas de autor/técnica y enlazarlas mediante un MOC.
5. Usar IA sólo para proponer preguntas y candidatos desde P0/P1; aceptar, rechazar y escribir la crítica el humano.
6. No esperar sincronización automática de saves, publish automático, mapeo de mandos ni botón de juego entre máquinas: nada de eso está implementado todavía.

## 6. Contrato ejecutable del puente (T5, S4/S5/S6)

El dato es `config/arr-stack/pkm/bridge-contract.toml` (`status = "planned"`: acordado y especificado, sin applier ni gate automático). El ejemplo trabajado, con ids sintéticos y una nota de autora hipotética, está en `docs/guides/pkm-bridge-worked-example.md`. La forma ejecutiva es:

- **Admisión:** cuatro preguntas obligatorias — «¿esto sirve a la PANSOFÍA?», «¿cuál es su dominio?», «¿cuánto cuesta guardarlo?», «¿cuánto cuesta leerlo?» — más la nota citante y la prueba de restore de T3 antes de admitir.
- **Dueñidad:** biblioteca P0+P1, vault P3+P4, P2 alquilado; dirección única `library_never_reads_vault`.
- **Identidad:** `igdb_id` como clave primaria, `wikidata_qid` como respaldo y `steam_appid` adicional sólo para builds de PC; el vault cita por id, el título es etiqueta, nunca clave de join.
- **Forma en el vault:** `PANSOFÍA → dominio → silo → MOC → nota atómica`, con notas `kind = "author"` y `kind = "technique"` que citan obras por id.
- **Límite de IA:** propone desde P0/P1 y prepara staging con procedencia; nunca autoriza ni escribe P3/P4.

| S6 | Estado en este task |
|---|---|
| Qué cambia | Contrato TOML, ejemplo trabajado y las secciones ejecutivas de este documento y de `docs/conventions/metadata-enrichment.md`. |
| Cómo se verifica | `bash scripts/check-doc-links.sh docs/guides/pkm-bridge-worked-example.md docs/research/videogames-polymath-learning.md docs/conventions/metadata-enrichment.md` → PASS. |
| Qué queda sintético | Título, autora, ids, notas del vault y costos de Q3/Q4 del ejemplo. |
| Fuera de alcance | Aplicador, admisión real, escrituras en el vault, UI-clicks, P3/P4 escritos por IA. |

## Índice de evidencia

- Intent del repo: `docs/guides/arr-stack-intent.md:8,12,19-27,38-39,65-73`.
- Protocolo de metadata: `docs/conventions/metadata-enrichment.md:10,22,35,48-52,62,76,106`; instancia T5 en §10 del mismo archivo.
- Almacenamiento y ciclo de vida: `docs/research/videogames-storage-budget.md:9-23,138,210`; `apps/media/romm/base/README.md:20,23,26,107`; `docs/adr/129-arr-stack-games-leg.md:97-101`.
- Prueba y límites del emulador: `upstream:homelab.feat-sdrl-emu-as-code/odd/tasks/sdrl-emu-as-code.md:L2-L4`; `upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md:98,123-125,141-146`.
- PKM: `upstream:pkm/200 - memoria/SILO - pkm/glosario del vault.md:27,41-45`; `upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:29,31-43,46-55,63-69,95`; `upstream:pkm/000 - objetivos/enfoque polimata largo plazo.md:3`.
- Ejemplo y dato del puente: `docs/guides/pkm-bridge-worked-example.md`; `config/arr-stack/pkm/bridge-contract.toml`.
