# Presupuesto de storage de la pata videojuegos — 400 GB como caso hipotético

Status: Research (`feat/arr-stack-videogames`, base `forgejo/main@a8e9e9517`). Spec: `odd/tasks/arr-stack-videogames.md` S4.
Responde "¿400 GB alcanza?". **No** decide topología de directorios ni clases de storage (S9 → `docs/guides/arr-stack-topology.md`).

## 1. La realidad medida, no la recordada

| Dato | Valor | Fuente |
|---|---|---|
| Pool `/home` | **810 GB** | `df -h`, medido en esta sesión |
| Usado | **499 GB** (65 %) | idem |
| **Disponible hoy** | **271 GB** | idem |
| Claim ya comprometido | **250 Gi** (`qbittorrent-data`) | `docs/guides/arr-stack-storage-strategy.md:49-52` |
| Backing | bind-mount `/home/.system/longhorn` → `/var/lib/longhorn` (ADR-012) | idem |

Dos correcciones al punto de partida del pedido:

1. **"800 gigas o quizás un poco más disponibles" es el tamaño del pool, no lo disponible.** El pool es 810 GB y de eso quedan 271 GB. La cifra de "290 GB libres" que circula en notas viejas está marcada como snapshot y hay que re-medirla (`docs/guides/torrent-provider-criteria.md:137-141`) — re-medida hoy: **271 GB**.
2. **400 GB no entra hoy.** Excede lo disponible en ~130 GB. No es un problema de configuración: es que no hay dónde. Entra únicamente con el NAS que el pedido anticipa, o reemplazando el NVMe.

Y hay una tercer restricción que no es de disco: **el mismo pool sirve a cine y música.** Un presupuesto de 400 GB para juegos no es "400 GB de juegos", es "400 GB que no van a las otras patas". El intent es compartido, así que la competencia también.

## 2. Qué ocupa qué, por orden de magnitud

Lo que sigue son **órdenes de magnitud, no mediciones de este host**. La verificación exacta es trivial y está en §5: el DAT publica tamaño y checksum por archivo, así que el número real se obtiene sumando el manifiesto antes de bajar nada.

| Plataforma | Clase de tamaño por título | Comentario |
|---|---|---|
| NES, SNES, GB/GBC, GBA, N64, NDS | MB a decenas de MB | El set cartucho completo es una fracción del presupuesto |
| PS1 | ~0,3–0,7 GB por título | El set óptico completo ya pesa cientos de GB |
| Dreamcast, Saturn, arcade | ~0,5–1,5 GB por título | MAME completo es grande por cantidad, no por pieza |
| GameCube / Wii | ~1,4 GB / ~4,7 GB | Wii es el primer salto real |
| PS2 | ~2–8 GB por título (DVD5/DVD9) | **El set completo es del orden de TB** — acá se rompe "tener todo" |
| PSP | ~0,5–1,8 GB | — |
| Wii U | ~5–20 GB | — |
| **PS3** | **~5–50 GB por título** | Blu-ray de doble capa; los AAA son el techo de la horquilla |
| **PS4** | **~20–100 GB por título** | Fuera de alcance por emulación (§ de viabilidad), pero relevante si se archiva |

**La asimetría que decide:** PS1 y todo lo anterior son "baratos" y el pedido tiene razón. **PS2 ya no es barato en su totalidad** (es barato *por título*) y **PS3 es el verdadero problema** — exactamente donde el pedido ubica el límite. La frase "toda la generación de PS3 para abajo" y "400 GB" no pueden ser verdaderas al mismo tiempo si "todo" significa "todos los juegos existentes".

## 3. Qué compra 400 GB, en la práctica

Con los números de §2, y asumiendo el canon curado en vez de la completitud:

| Escenario | Qué entra | ¿Cabe en 400 GB? |
|---|---|---|
| **A. Canon retro + PS1 curado** | Sets cartucho completos (NES→GBA), N64 y NDS curados, PS1 curado (~80–120 títulos), Dreamcast/Saturn curados | **Sí, con margen.** Es el mejor retorno por GB del proyecto |
| **B. A + PS2 curado** | Lo anterior + ~40–60 títulos de PS2 | **Sí, al límite** |
| **C. B + PS3 curado** | Lo anterior + 8–15 títulos de PS3 | **No en 400**; sí en ~700 |
| **D. "Toda la generación de PS3 para abajo"** | completitud | **No.** Ni en 400 ni en 2 TB |
| **E. D + PS4** | completitud incluyendo PS4 | **No.** Orden de magnitud de 10 TB+ |

**Respuesta a "¿alcanza?": alcanza para el canon, no para la generación.** Y el canon es lo que el intent pide: `docs/guides/arr-stack-intent.md` §3 dice explícitamente que la completitud de una consola es una biblioteca sin tesis.

Nota de coherencia: el escenario C —PS3 curado— es **inútil hoy** aunque sobre disco, porque el host no corre RPCS3 de forma usable (`docs/research/games-hardware-viability.md` §4). Comprar PS3 antes de la GPU es comprar bytes que no se pueden abrir.

## 4. El horizonte NAS 16 TB

Un NAS de 16 TB no cambia la restricción, la **mueve de lugar**:

- **Lo que se destraba:** el escenario D deja de ser imposible, y con eso el intent cambia de "canon" a "cobertura" — que es una decisión de estudio, no de disco.
- **Lo que no se destraba:** la restricción real de un aprendizaje de largo plazo es **atención**, no almacenamiento (`docs/guides/arr-stack-intent.md` §4, pregunta 3). 16 TB de juegos que nadie va a jugar son 16 TB de deuda.
- **Lo que cambia en la arquitectura:** hoy la biblioteca vive en Longhorn sobre el NVMe (ADR-012). Un NAS introduce una segunda capa de storage y una pregunta que este documento no puede responder — ¿la biblioteca vive en el NAS y el clúster la monta, o se replica? Eso es S9 y depende de si el NAS expone NFS/SMB y si Longhorn puede construir sobre él. **Decisión diferida a propósito:** no se dimensiona la topología contra un hardware que no existe.

**Regla de traspaso:** cuando el NAS exista, se re-mide antes de re-planificar. Lo que este documento aporta es la tabla de §2, que no depende del pool.

## 5. Cómo obtener los números reales (barato y previo a cualquier compra de disco)

El tamaño de un set no se estima: se lee del manifiesto. Antes de comprometer un presupuesto de pata:

1. Bajar el DAT del set que interesa (No-Intro para cartucho, Redump para óptico).
2. Sumar tamaños declarados en el manifiesto — es una pasada, sin descargar ROMs.
3. Comparar contra el disponible medido, no contra el recordado.

Ese paso convierte §2 de orden de magnitud en presupuesto defendible, y es coherente con la razón por la que la lane DAT es primaria: **el manifiesto es el presupuesto** (`docs/research/videogames-lane.md` §5).

## 6. Veredicto

1. **Hoy hay 271 GB disponibles**, no 800. El pool es 810 y ya hay 250 Gi comprometidos.
2. **400 GB es un techo hipotético por encima de lo disponible**: entra sólo con NAS o reemplazo del NVMe. Como caso de estudio sirve; como plan, no.
3. **Con 400 GB la pata entrega el canon retro + PS1 y, al límite, PS2 curado.** Eso es muchísimo material de estudio y es exactamente lo que el intent justifica.
4. **PS3 no se compra antes de la GPU.** Bytes que no se pueden abrir no son biblioteca.
5. **La completitud no es el objetivo y no cabe.** Ningún pool razonable hace caber "toda la generación", y el intent tampoco la quiere.

## 7. Gaps declarados

- Todos los tamaños por plataforma son **órdenes de magnitud**, no mediciones. La verificación está descripta en §5 y no se ejecutó en esta sesión (requeriría bajar manifiestos DAT).
- El disponible (271 GB) es una foto de este momento y puede moverse: re-medir antes de decidir.
- El tamaño del pool tras el NAS es una intención de compra, no un hardware existente; ninguna cifra de este documento depende de él.
