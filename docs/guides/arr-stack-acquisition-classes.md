# Clases de adquisición de la pata juegos — PC primero, emulación como residual

**La emulación es el fallback del residual, nunca el plan de adquisición.**

Status: Active (`feat/arr-stack-games`, base `forgejo/main@24a17c244`). Spec: `odd/tasks/arr-stack-games.md` T3, S4.
SSOT de *por dónde entra un título*. No reemplaza a `docs/guides/arr-stack-standards.md` L3c (diseño de la pata) ni a ADR-129 (la lane DAT y su verificación): dice a cuál de las dos superficies de adquisición pertenece cada título y en qué orden se decide. Sin MATERIAL secreto.

## 1. Las dos clases

ADR-129 modela **una** lane —DAT-first— y la evidencia medida dice que la mayoría de los títulos que el intent quiere no pasa por ella: **tiene versión de PC**. Son dos clases, y el reparto no es parejo:

| | **Clase A** — hay versión de PC | **Clase B** — exclusivo de plataforma |
|---|---|---|
| Cobertura (**medida**) | PS4 **90,3 %** (3.003/3.325) · PS3 **57,4 %** (1.045/1.819) | residual: PS4 **9,7 %** · PS3 **42,6 %** |
| Cómo entra | storefront (Steam / GOG / Epic) | set DAT verificado por hash; sin set, emulador / port / recompilación |
| Cómo corre | **Proton** | RPCS3 · shadPS4 · port nativo · recompilación estática |
| Papel | **default** | excepción |

**Qué es "medido" acá, y qué no.** Las dos cifras son **medidas** por intersección de categorías sobre **títulos notables** — el denominador es "un juego que un crítico nombraría", no todos los SKU del catálogo: PS4 3.003/3.325 y PS3 1.045/1.819 con release de PC. La estimación sobre el catálogo completo de SKU es otra cosa, no está medida y va aparte: `[estimado 55-75% PS4 / 25-45% PS3]`. Las dos se mueven con la era: cuanto más viejo el título, más probable que haya salido en PC **después** (remaster), y cuanto más nuevo, más probable que el exclusivo siga siéndolo.

**Por qué la Clase A no es un problema de emulación.** Proton es una **capa de compatibilidad**, no un emulador: el juego es x86-64 y **se ejecuta nativo en la CPU**; lo que se traduce es la *API* —DXVK lleva D3D9/10/11 a Vulkan y VKD3D-Proton lleva D3D12 a Vulkan— más las llamadas de Windows. El overhead es de un dígito porcentual y no escala con la dificultad del título. Un emulador hace lo contrario: traduce instrucciones de otra arquitectura y paga por ello. RPCS3 emula **PowerPC** (PPU y sobre todo los SPU del Cell), que es la razón por la que PS3 es caro donde es caro; shadPS4 no traduce ISA (Jaguar también es x86-64) pero reimplementa syscalls y GPU por alto nivel, y ahí paga. La conclusión práctica: **para un 90,3 % de los notables de PS4 el emulador es irrelevante porque no hay nada que emular** — hay una build que corre.

**Dónde se concentra la Clase B.** No está repartida: está exactamente donde duele. En PS3 es la primera party de Sony de la era — **Uncharted 1-3, inFamous, Killzone, Resistance, God of War III/Ascension, Gran Turismo, MotorStorm, LittleBigPlanet** —, que nunca salió de la consola y además es la clase de título que más exige al SPU del Cell. En PS4 el residual es chico y también es first-party: **Bloodborne, Gravity Rush 2, The Last Guardian, inFamous Second Son**. Es el catálogo que un estudio de la obra quiere, no el que sobra.

Una consecuencia de presupuesto, no de gusto: un título de Clase A **no necesita set DAT** —se instala desde el storefront— así que no entra al presupuesto del corpus (`docs/research/videogames-storage-budget.md`, que mide sets). Los 271 GB medidos se reparten sobre el residual y sobre el retro, no sobre el catálogo entero.

## 2. Árbol de decisión

Se ejecuta **por título**, no por plataforma. Son dos consultas —una ficha de catálogo y una página de estado de anti-cheat—, no una investigación.

```text
¿Hay versión de PC?  (cualquier era, cualquier remaster)
│
├── SÍ ──► ¿kernel anti-cheat?  ¿delistado?  ¿port roto en su salida?
│          │
│          ├── NO ──► CLASE A: comprar en storefront → Proton → jugar.
│          │           (es el default: 90,3 % PS4 / 57,4 % PS3 de los notables)
│          │
│          └── SÍ ──► ¿existe build GOG/DRM-free, o la comunidad parcheó el port?
│                     │
│                     ├── SÍ ──► esa build, sin revalidación de DRM y sin launcher
│                     │            (si el anti-cheat es de kernel, no hay build que salve
│                     │             el multijugador: se juega el modo que no lo usa)
│                     │
│                     └── NO ──► CLASE B degradada: emulación de la versión de consola
│                                 (se pierde el original de PC; se anota por qué)
│
└── NO ──► CLASE B: exclusivo de plataforma
           │
           ├── era PS3 ──► RPCS3  (set DAT Redump PS3 verificado por hash;
           │                        caro donde el título usa los SPU)
           │
           ├── era PS4 ──► shadPS4  ·o·  port nativo (bbport)  ·o·
           │               recompilación estática (bloodborne-recomp)
           │               — las tres necesitan el eboot.bin propio (§4)
           │
           └── arcade / Japan-only / revisión sólo-consola ──► MAME o FBNeo
                               (set arcade), o la revisión y la región de esa versión:
                               un título que existe sólo en Japón no tiene "la" ROM,
                               tiene la de esa región y esa revisión, y el DAT lo dice
```

Tres reglas del árbol, porque son las que se olvidan:

1. **La pregunta es "cuál es la puerta más barata por título", no "corre el emulador".** Empezar por el emulador es empezar por la puerta más cara y la que menos títulos cubre.
2. **Caer de Clase A a Clase B es la única dirección permitida**, y sólo por un motivo de §3. Al revés —emular porque el emulador está instalado— es el error que este documento existe para impedir.
3. **`¿hay versión de PC?` se responde con una ficha, no con memoria.** Remasters de 2024 (Red Dead Redemption) existen y el conocimiento del modelo suele estar dos años atrás.

## 3. "Versión de PC" no es "confiable"

La Clase A es el default, no una garantía. Seis modos de falla, con el ejemplo que los ancla. Un título de Clase A deja de serlo cuando cae en uno de estos y no hay build alternativa.

| Modo de falla | Qué rompe | Ejemplos |
|---|---|---|
| **Revalidación de DRM (Denuvo)** | exige check-in online periódico y ata la máquina; sin servidor la build no arranca, y el servidor no es eterno. Un corpus de diez años no se apoya en eso. | **Resident Evil Village** (Denuvo + el anti-tamper propio de Capcom), **Assassin's Creed Origins** (Denuvo; además arrastra Ubisoft Connect) |
| **Launcher obligatorio** | el storefront no es el ejecutable real: hay una segunda cuenta, una segunda plataforma y un segundo login entre vos y el juego. | **Red Dead Redemption 2** (Rockstar Launcher **y** Social Club sobre Steam), **Alan Wake 2** (exclusivo de Epic: la tienda *es* el launcher) |
| **Deslistado** | la página existe y no se puede comprar; el título no es adquisible por vía legítima hasta que lo relisten. | **Scott Pilgrim vs. The World** (delistado 2014, vuelto a listar 2021), **Deadpool** (2013, deslistado 2014 por licencia), **la trilogía original de GTA** (deslistada nov-2021 al salir la Definitive Edition) |
| **Port que salió roto** | corre y no se puede jugar: framerate, stutter de compilación de shaders, memoria. Requiere parches que llegan tarde o nunca. | **Batman: Arkham Knight** PC 2015 (retirado de la venta y re-lanzado tras ~4 meses de parches), **The Last of Us Part I** PC 2023 (stutter de compilación de shaders al salir) |
| **Kernel anti-cheat que bloquea Linux** | no es un problema de rendimiento: el driver de anillo 0 no corre bajo Proton y el juego no inicia, o inicia y rechaza. Ninguna GPU lo arregla. | **Valorant** (Vanguard: driver de kernel, exige Windows, rechaza Linux y VMs), **Rainbow Six Siege** (BattlEye: sin soporte de Linux/Steam Deck) |
| **Binarios de 32 bits** | el ejecutable es un binario de 32 bits con techo de espacio de direcciones; los ports de la era necesitan parche LAA para no crashear con texturas y mods. | **The Elder Scrolls IV: Oblivion** (32 bits, LAA), **Fallout: New Vegas** (32 bits, LAA) |

Lo que estos seis modos tienen en común: **el fallo no está en la plataforma, está en la build**. Por eso el árbol pregunta por el título y no por "PC sí/no", y por eso un título de Clase A que falla acá vuelve a Clase B —el modo degradado está declarado en el árbol, no improvisado.

## 4. Las tres rutas de un exclusivo de plataforma

Tres cosas distintas que se nombran como si fueran una. La confusión produce discusiones circulares del tipo "¿y si hago un port?", que es una pregunta de otro orden.

- **Emulación** — RPCS3 (PS3), shadPS4 (PS4). Necesita el core del emulador, el firmware/BIOS que ese core exige por diseño, y tu propio volcado del juego. Es la única de las tres que **generaliza**: un emulador cubre un catálogo entero.
- **Port nativo** — reimplementación del juego compilada como binario nativo (x86-64, Linux). Necesita **tu copia del original** en runtime para leer los assets. Ejemplo vivo: **`bbport`** (0.7, oct-2026) para Bloodborne, Linux y Windows.
- **Recompilación estática** — se levanta el código máquina del binario de consola a C y se recompila nativo; el resultado es código propio, no un emulador interpretando. Necesita **tu propio ejecutable de consola** como entrada del levantamiento. Ejemplo vivo: **`bloodborne-recomp`** (0.10.1, nov-2026).

**Las tres siguen exigiendo tu propio `eboot.bin` o tu propio disco.** `bbport` y `bloodborne-recomp` distribuyen **código, nunca assets**: sin tu copia legal del juego no hay nada que cargar. Esto no es una nota legal al pie — es la razón por la que estas rutas no son una lane de adquisición: **no reemplazan al set DAT, lo consumen**. Un set Redump PS4 verificado por hash es el insumo de las tres.

Y una consecuencia de escala que evita un plan equivocado: port y recompilación son **proyectos por título**. Bloodborne tiene los dos porque es el título que moviliza a la comunidad; Uncharted 2 no los tiene y no los va a tener. Para el resto del residual la única ruta es la emulación, así que una novedad de octubre de 2026 en un título no degrada al emulador como plan del catálogo.

## 5. Fuentes admitidas para este documento

Este documento hace una pregunta de **estado**, no de metadata: *¿esta build corre, se puede comprar, y con qué anti-cheat?* Las fuentes son tres clases y nada más:

- **Storefronts** (Steam, GOG, Epic): existencia, precio, deslistado, y qué DRM/launcher declara la ficha.
- **Catálogos tipo PCGamingWiki**: DRM por título, launcher obligatorio, 32/64 bits, fixes conocidos, estado del port.
- **Páginas de estado tipo *are we anti-cheat yet***: qué anti-cheat usa el título y si es de kernel, y por lo tanto si corre bajo Proton.

**Nada de fuentes de piratería, repacks ni mirrors de ROMs**: no son admisibles como fuente (`docs/research/videogames-sources-index.md` §0, letra (a)) ni como insumo. Un set DAT es un **manifiesto**, no una descarga, y el corpus se verifica por hash.

Estas tres clases son **instrumento de decisión**, no fuente de metadata: no alimentan P0–P2 y este documento no propone agregarlas al registro curado (`docs/research/videogames-sources-index.md`), cuya lista sólo crece por propuesta con las cuatro letras escritas.

## 6. Enmienda al estándar

`docs/guides/arr-stack-standards.md` §L3c lleva una viñeta que declara las dos clases y su orden; esta sección existe para que la enmienda y su motivo estén en el mismo lugar. Lo que **no** cambia: ADR-129, la lane DAT como forma de verificar, el writer único de `media/games`, RomM como consumer RO, el orden invertido corpus→reader. Lo que sí se precisa: **la lane DAT es primaria dentro de la Clase B (exclusivos y retro)**, no sobre el catálogo entero.

Relacionados: `docs/adr/129-arr-stack-games-leg.md` (lane DAT y verificación) · `docs/guides/arr-stack-standards.md` L3c · `docs/research/videogames-lane.md` §5 (adquisición) · `docs/research/games-hardware-viability.md` §3 (las tres rutas de Bloodborne y el veredicto por título) · `docs/guides/arr-stack-intent.md` §3 (el canon, no la completitud) · `.agents/skills/arr-games/SKILL.md` (el *how* ejecutable).
