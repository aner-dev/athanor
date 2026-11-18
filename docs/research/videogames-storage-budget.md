# Presupuesto de storage de la pata videojuegos — el corpus medido contra 271 GiB y la hipótesis de 400 GB

Status: Research (`feat/arr-stack-games`; hereda `feat/arr-stack-videogames`). Spec: `odd/tasks/arr-stack-games.md` T4 (spec S4 de `odd/tasks/arr-stack-videogames.md`). Responde "¿400 GB alcanza?" con los DAT sumados, no con estimaciones. **No** decide topología de directorios ni clases de storage (S9 → `docs/guides/arr-stack-topology.md`).

## 1. La realidad medida, no la recordada

| Dato | Valor | Fuente |
|---|---|---|
| Pool `/home` | **810 GiB** | `df -h /home`, re-medido 2026-11-17 |
| Usado | **499 GiB** (65 %) | idem |
| **Disponible hoy** | **271 GiB** | idem |
| Claim ya comprometido | **250 Gi** (`qbittorrent-data`) | `docs/guides/arr-stack-storage-strategy.md:49-52` |
| Backing | bind-mount `/home/.system/longhorn` → `/var/lib/longhorn` (ADR-012) | idem |

`df -h` usa potencias de 1024: los "G" de arriba son GiB. Todo este documento cita GiB, y la hipótesis de 400 GB se trata como 400 GiB para que la comparación sea con la misma unidad.

Dos correcciones al punto de partida del pedido:

1. **"800 gigas o quizás un poco más disponibles" es el tamaño del pool, no lo disponible.** El pool es 810 GiB y de eso quedan 271 GiB. La cifra de "290 GB libres" que circula en notas viejas está marcada como snapshot y hay que re-medirla (`docs/guides/torrent-provider-criteria.md:137-141`) — re-medida el 2026-11-17: **271 GiB**.
2. **400 GiB no entra hoy.** Excede lo disponible en ~129 GiB. No es un problema de configuración: es que no hay dónde. Entra únicamente con el NAS que el pedido anticipa, o reemplazando el NVMe.

Y hay una tercer restricción que no es de disco: **el mismo pool sirve a cine y música.** Un presupuesto de 400 GB para juegos no es "400 GB de juegos", es "400 GB que no van a las otras patas". El intent es compartido, así que la competencia también.

## 2. Qué ocupa qué, medido sobre los DAT

Lo que sigue **no son órdenes de magnitud**: es la suma de los tamaños declarados en el manifiesto de cada set, hecha el 2026-11-17. Doce DAT, **cero ROMs descargadas** — el DAT publica nombre, tamaño y checksum por archivo, así que el tamaño del set se lee antes de bajar nada (§5).

### 2.1 El corpus, set por set

| Set | Fuente | Entradas | Archivos | Tamaño declarado (GiB) | × 271 GiB | DAT (KiB) | Versión del DAT |
|---|---|---:|---:|---:|---:|---:|---|
| Nintendo Entertainment System | No-Intro | 4.502 | 4.504 | 1,11 | 0,004× | 2.127 | `20260704-141639` |
| Super Nintendo Entertainment System | No-Intro | 4.127 | 4.127 | 5,91 | 0,02× | 1.762 | `20260614-014159` |
| Game Boy | No-Intro | 1.997 | 1.997 | 0,45 | 0,002× | 799 | `20260707-013717` |
| Game Boy Color | No-Intro | 2.037 | 2.037 | 2,99 | 0,01× | 800 | `20260707-012821` |
| Game Boy Advance | No-Intro | 3.533 | 3.533 | 28,83 | 0,11× | 1.346 | `20260707-143610` |
| Nintendo 64 | No-Intro | 1.156 | 1.156 | 19,61 | 0,07× | 454 | `20260609-194259` |
| Sega Mega Drive / Genesis | No-Intro | 2.862 | 2.863 | 3,82 | 0,01× | 1.297 | `20260629-112427` |
| Nintendo DS | No-Intro | 7.662 | 7.662 | 401,01 | 1,48× | 2.986 | `20260707-052245` |
| PlayStation | Redump | 10.914 | 60.168 | 4.693,04 | 17,3× | 12.458 | `2026-06-15 11-55-46` |
| PlayStation 2 | Redump | 11.774 | 14.980 | 26.112,51 | 96,4× | 4.647 | `2026-06-15 03-41-38` |
| GameCube | Redump | 2.019 | 2.019 | 2.742,75 | 10,1× | 694 | `2026-06-13 18-14-01` |
| Wii | Redump | 3.780 | 3.780 | 16.669,96 | 61,5× | 1.325 | `2026-06-15 03-13-28` |
| **Total, 12 sets** | — | **56.363** | **108.826** | **50.681,99** | **187×** | 30.695 | — |

Los 12 sets suman **50.681,99 GiB = 49,5 TiB** (54.419,37 GB decimales): **187× lo disponible** y **126,7× la hipótesis de 400 GiB**. La aritmética sale de sumar el atributo `size` de cada `rom`/`disk` declarado bajo cada `game` — el script imprime la suma, no se estimó ningún valor.

### 2.2 Cómo se midió, y por qué no contra la fuente oficial

Las dos fuentes oficiales no respondieron desde este host el 2026-11-17:

- **Redump** (`redump.org`): `curl -sS -m 25 https://redump.org/downloads/` → `curl: (7) Failed to connect to redump.org:443 after 216 ms: Could not connect to server`. Sin `403` ni contenido: la conexión no se establece.
- **DAT-o-MATIC** (No-Intro): la página de descarga devuelve el gate de términos y, al pedir cualquier otra vista, la página de ban — `curl -sSL "https://datomatic.no-intro.org/index.php?page=show"` → `Something went wrong with your client or another client on your network: Wrong parameter(s) in URL. Error ID: 942. The ban is lifted automatically after 3 days (90 days for a ban of a whole network)`. El texto admite que el ban puede ser de otro cliente de la misma red; se levanta solo en 3 días.

Lo que sí respondió es un espejo que empaqueta los DAT oficiales tal cual los publica cada proyecto, incluida la versión propia de cada DAT en su `<header>`:

- Release `Daily_Rebuild` de `github.com/hugo19941994/auto-datfile-generator`
- `no-intro.zip` — 106.776.071 B, actualizado **2026-07-08**; los DAT internos declaran versiones `2026-06-09` a `2026-07-07`
- `redump.zip` — 27.722.918 B, actualizado **2026-11-16**; los DAT internos declaran versión `2026-06-13` a `2026-06-15`

Cada fila de §2.1 cita la **versión del propio DAT**, que es la fecha de publicación del set y no la del espejo. Procedencia a tener en cuenta al leer: los números de No-Intro son de julio de 2026, los de Redump de junio de 2026.

Reproducible con esto (§5 repite el método):

```
mkdir -p /tmp/dat-measure && cd /tmp/dat-measure
curl -sSL -O https://github.com/hugo19941994/auto-datfile-generator/releases/latest/download/no-intro.zip
curl -sSL -O https://github.com/hugo19941994/auto-datfile-generator/releases/latest/download/redump.zip
unzip -j -o no-intro.zip "Nintendo - Super Nintendo Entertainment System (*" -d dats
unzip -j -o redump.zip  "Sony - PlayStation - Datfile (*" -d dats
file dats/*        # todos son "XML 1.0 document, ASCII text": manifiestos, no contenido
```

### 2.3 Variantes del mismo set

Tres sets se publican en más de una variante; se cuenta la canónica para no duplicar, y la diferencia medida entre variantes es despreciable o nula:

| Set | Variante contada | Variante alterna | Diferencia medida |
|---|---|---|---|
| NES | Headered — 4.502 entradas, 1,11 GiB | Headerless — 4.506 entradas, 1,11 GiB | mismo orden (el header iNES es de 16 B por archivo) |
| Nintendo 64 | BigEndian — 1.156 entradas | ByteSwapped — 1.156 entradas | **21.052.319.200 B idénticos**: el byte order no cambia el tamaño |
| Nintendo DS | Encrypted — 7.662 entradas, 401,01 GiB | Decrypted — 7.673 entradas, 401,14 GiB | 0,13 GiB (0,03 %) |

### 2.4 Presupuesto real: qué entra en los 271 GiB

Con 271 GiB disponibles hoy:

| Set | GiB | ¿Entra completo? |
|---|---:|---|
| NES + SNES + GB + GBC + GBA + N64 + Mega Drive/Genesis (7 sets cartucho, sin DS) | **62,72** | **Sí** — 23,1 % de lo disponible, sobran 208 GiB |
| Nintendo DS | 401,01 | No — 1,48× lo disponible |
| GameCube | 2.742,75 | No — 10,1× |
| PlayStation | 4.693,04 | No — 17,3× |
| Wii | 16.669,96 | No — 61,5× |
| PlayStation 2 | 26.112,51 | No — 96,4× |
| **Los 12 a la vez** | **50.681,99** | **No — 187×** |

Contra la hipótesis de 400 GiB:

- **Nintendo DS solo ya es el 100,3 % de los 400 GiB.** La clase cartucho completa —los 8 sets— son 463,73 GiB: no entra en 400. Lo que entra en 400 es el cartucho *sin* DS (62,72 GiB) más óptico curado.
- Los sets ópticos completos van de **6,9×** (GameCube) a **65,3×** (PlayStation 2) la hipótesis. Wii es 41,7× y PlayStation 11,7×.
- **400 GiB sobre 271 tampoco abre una clase nueva.** Con el canon medido abajo (216,6 GiB) los 183,4 GiB restantes son, al promedio medido de PS2, **≈83 títulos más de PS2**. Nada más: no habilitan DS completo ni un set óptico completo.

**No es inflación de variantes regionales.** Filtrando el manifiesto a las entradas `(USA`/`(World` — medido sobre los mismos DAT, todas las revisiones siguen contadas:

| Set | Total (GiB) | Solo USA/World (GiB) | % del set |
|---|---:|---:|---:|
| 7 sets cartucho juntos | 62,72 | **24,40** | 38,9 % |
| Nintendo DS | 401,01 | 93,93 | 23,4 % |
| GameCube | 2.742,75 | 951,80 | 34,7 % |
| PlayStation | 4.693,04 | 900,04 | 19,2 % |
| Wii | 16.669,96 | 6.562,90 | 39,4 % |
| PlayStation 2 | 26.112,51 | 5.810,19 | 22,3 % |
| **12 sets juntos** | **50.681,99** | **14.343,25** (14,0 TiB) | 28,3 % |

Con el filtro más agresivo que el manifiesto permite —sólo USA/World— el corpus sigue siendo **53× lo disponible**. El muro es el tamaño de los discos, no la cantidad de variantes.

**Promedios medidos por título** (suma del DAT ÷ entradas del DAT; sirven para presupuestar el canon y nada más):

| Set | Por título | Set | Por título |
|---|---:|---|---:|
| NES | 0,3 MiB | Nintendo DS | 53,6 MiB |
| Game Boy | 0,2 MiB | PlayStation | 0,430 GiB |
| Game Boy Color | 1,5 MiB | GameCube | 1,358 GiB |
| SNES | 1,5 MiB | Wii | 4,410 GiB |
| Mega Drive/Genesis | 1,4 MiB | PlayStation 2 | 2,218 GiB |
| Game Boy Advance | 8,4 MiB | Nintendo 64 | 17,4 MiB |

Con esos promedios el canon de §3 deja de ser una corazonada:

- **Escenario A** = 7 sets cartucho (62,72 GiB) + PS1 curado 100 títulos (100 × 0,430 = 43,0 GiB) = **105,7 GiB**: 39 % de lo disponible, sobran 165 GiB. Es el 26 % de los 400 GiB.
- **Escenario B** = A + PS2 curado 50 títulos (50 × 2,218 = 110,9 GiB) = **216,6 GiB**: 80 % de lo disponible, sobran 54,4 GiB. Es el 54 % de los 400 GiB.

Conclusión medida: **los 271 GiB de hoy alcanzan para el canon A y B**, y los 400 GiB hipotéticos no compran ninguna clase de set que no entre hoy — compran más títulos ópticos y nada más. Lo que no entra es la completitud, y el primer muro no es PS3: es el **Nintendo DS** (401 GiB), el primer set que excede tanto lo disponible como la hipótesis.

### 2.5 Qué no dicen estos números

- Son **tamaños declarados, sin comprimir**: imagen de disco tal cual (`.cue`+`.bin` en Redump, ROM en No-Intro). Cuánto baja con CHD/7z **no está medido** y no se estima acá: medirlo exige contenido, y este trabajo se hizo sin descargar una sola ROM.
- Son **todos los dumps del set** (regiones y revisiones), no un set 1G1R. El filtro USA/World de §2.4 es una cota inferior grosera, no un 1G1R.
- Faltan plataformas: PS3, PSP, Wii U, PS4, Dreamcast, Saturn y arcade/MAME siguen sin medir (§7).

## 3. Qué compra 400 GB, en la práctica

Con los promedios medidos de §2.4, y asumiendo el canon curado en vez de la completitud:

| Escenario | Qué entra (medido) | ¿Cabe en 400 GiB? |
|---|---|---|
| **A. Canon retro + PS1 curado** | 7 sets cartucho completos (62,72 GiB) + PS1 100 títulos (43,0 GiB) = **105,7 GiB** | **Sí, con margen** — 26 % de 400, 39 % de lo disponible |
| **B. A + PS2 curado** | Lo anterior + 50 títulos de PS2 (110,9 GiB) = **216,6 GiB** | **Sí** — 54 % de 400; en los 271 de hoy entra con 54,4 GiB de margen |
| **C. B + PS3 curado** | Lo anterior + 8–15 títulos de PS3 | **PS3 sin medir** (§7). B ya consume el 80 % de lo disponible: con 271 GiB, C no entra |
| **D. "Toda la generación de PS3 para abajo"** | completitud de los 12 sets medidos = **50.681,99 GiB (49,5 TiB)** | **No.** 187× lo disponible, 127× la hipótesis |
| **E. D + PS4** | completitud incluyendo PS4 (sin medir) | **No.** D por sí solo ya son 49,5 TiB |

**Respuesta a "¿alcanza?": alcanza para el canon, no para la generación.** Y el canon es lo que el intent pide: `docs/guides/arr-stack-intent.md` §3 dice explícitamente que la completitud de una consola es una biblioteca sin tesis.

La medición corrige una intuición de la versión anterior de este documento: **PS1 tampoco es barato en su totalidad.** Es barato *por título* (0,430 GiB medidos) pero su set completo son 4.693 GiB, 17,3× lo disponible. La asimetría cartucho/óptico es real en el promedio por título —una ROM de NES pesa 0,3 MiB y un disco de PS2 2,2 GiB— y es exactamente lo que hace viable el canon y no la completitud.

Nota de coherencia: el escenario C —PS3 curado— es **inútil hoy** aunque sobre disco, porque el host no corre RPCS3 de forma usable (`docs/research/games-hardware-viability.md` §4). Comprar PS3 antes de la GPU es comprar bytes que no se pueden abrir.

## 4. El horizonte NAS 16 TB

Un NAS de 16 TB no cambia la restricción, la **mueve de lugar**. Y la medición acota qué destraba exactamente (16 TB son 14,55 TiB si el fabricante usa la unidad decimal):

- **Lo que destraba:** un set óptico completo entra — PlayStation (4,58 TiB) y GameCube (2,68 TiB) sí; **Wii (16,28 TiB) y PlayStation 2 (25,50 TiB) no**. No destraba la completitud: D son 49,5 TiB medidos. Con el canon medido (A/B: 105,7–216,6 GiB) el NAS no agrega nada al plan del canon; agrega cobertura si eso fuera el objetivo.
- **Lo que no se destraba:** la restricción real de un aprendizaje de largo plazo es **atención**, no almacenamiento (`docs/guides/arr-stack-intent.md` §4, pregunta 3). 16 TB de juegos que nadie va a jugar son 16 TB de deuda. La medición no toca ese argumento: lo refuerza, porque 49,5 TiB de completitud es precisamente la biblioteca sin tesis.
- **Lo que cambia en la arquitectura:** hoy la biblioteca vive en Longhorn sobre el NVMe (ADR-012). Un NAS introduce una segunda capa de storage y una pregunta que este documento no puede responder — ¿la biblioteca vive en el NAS y el clúster la monta, o se replica? Eso es S9 y depende de si el NAS expone NFS/SMB y si Longhorn puede construir sobre él. **Decisión diferida a propósito:** no se dimensiona la topología contra un hardware que no existe.

**Regla de traspaso:** cuando el NAS exista, se re-miden los DAT que falten (§7) y se repite la suma. Lo que este documento aporta es §2, que no depende del pool.

## 5. Cómo reproducir la medición (ejecutado, no descripto)

El tamaño de un set no se estima: se lee del manifiesto.

1. Bajar el DAT del set (No-Intro para cartucho, Redump para óptico, o el espejo de §2.2 mientras la fuente oficial esté caída o baneada).
2. Verificar que lo bajado es un manifiesto: `file *.dat` → `XML 1.0 document, ASCII text`. Si empieza a llegar contenido binario, se corta ahí.
3. Sumar el atributo `size` de cada `rom`/`disk` de cada `game` del DAT. Una pasada, sin descargar ROMs:

```python
import xml.etree.ElementTree as ET, sys
total = games = 0
for ev, el in ET.iterparse(sys.argv[1], events=("end",)):
    tag = el.tag.split("}")[-1]
    if tag in ("game", "machine"):
        games += 1
        total += sum(int(s.get("size", "0")) for s in el.iter()
                     if s.tag.split("}")[-1] in ("rom", "disk", "media"))
        el.clear()
print(sys.argv[1], games, total, f"{total / 1024**3:,.2f} GiB")
```

4. Comparar contra el disponible medido (271 GiB), no contra el recordado.

Ese paso convirtió §2 de orden de magnitud en presupuesto, y es coherente con la razón por la que la lane DAT es primaria: **el manifiesto es el presupuesto** (`docs/research/videogames-lane.md` §5).

## 6. Veredicto

1. **Hoy hay 271 GiB disponibles**, no 800. El pool es 810 y ya hay 250 Gi comprometidos.
2. **400 GiB no entra hoy y, medido, tampoco cambia la clase de lo que entra**: sobre los 271 de hoy ya entran el canon A y B (105,7 y 216,6 GiB). Los ~183 GiB extra son títulos ópticos, no sets completos.
3. **Lo que no entra es la completitud, y el primer muro es el Nintendo DS** (401,01 GiB, el 100,3 % de la hipótesis de 400 y 1,48× lo disponible) — no PS3, que viene después. Los 12 sets medidos son 50.681,99 GiB (49,5 TiB).
4. **PS3 no se compra antes de la GPU.** Bytes que no se pueden abrir no son biblioteca.
5. **La completitud no es el objetivo y no cabe.** Ningún pool razonable hace caber "toda la generación", y el intent tampoco la quiere.

## 7. Gaps declarados

**Medido el 2026-11-17** (12 DAT, suma de tamaños declarados, §2): NES, SNES, Game Boy, Game Boy Color, Game Boy Advance, Nintendo 64, Mega Drive/Genesis, Nintendo DS, PlayStation, PlayStation 2, GameCube, Wii — con sus variantes NES Headerless, N64 ByteSwapped y NDS Decrypted.

**Estimado todavía, no medido:**

- **PS3, PSP, Wii U, PS4, Dreamcast, Saturn y arcade/MAME.** Los DAT de PS3 (`Sony - PlayStation 3 - Datfile (4503)`) y PSP (`Sony - PlayStation Portable - Datfile (3500)`) están en el mismo `redump.zip` de §2.2 y se miden con el comando de §5 sin bajar nada más; quedaron fuera del alcance de T4. PS4, Dreamcast, Saturn y MAME requieren sus propios manifiestos.
- **Compresión.** Los tamaños de §2 son imágenes sin comprimir. Cuánto ocupa el mismo set en CHD/7z no está medido y no se estima: exigiría contenido.
- **1G1R.** El filtro USA/World de §2.4 es una cota inferior, no un set 1G1R. Si el plan necesita el número de un set 1G1R, falta medirlo.

**Procedencia y vigencia:**

- Los números salen de un espejo (§2.2) porque `redump.org` no acepta conexión y DAT-o-MATIC devuelve ban a esta red hasta ~2026-11-20 (error ID 942). Cuando el ban se levante, la re-medición contra la fuente oficial es el mismo procedimiento de §5.
- Los DAT de No-Intro del espejo son de julio de 2026 y los de Redump de junio de 2026 — de ahí las fechas de la tabla. Un set que creció desde entonces no aparece acá.
- El disponible (271 GiB) es una foto de este momento y puede moverse: re-medir antes de decidir.
- El tamaño del pool tras el NAS es una intención de compra, no un hardware existente; ninguna cifra de §2 depende de él.
