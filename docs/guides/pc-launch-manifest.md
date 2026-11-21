# Manifest de lanzamiento PC — títulos de Clase A sin click-ops

Status: Active (`feat/arr-stack-videogames`). Spec: `odd/tasks/games-input-launch-pkm-plane.md` T4 (S2, S3, S4, S6). Sin MATERIAL secreto, sin red y sin hardware. Es la interfaz declarativa del lanzamiento PC: la declaración se revisa como diff y el aplicador la materializa; no hay paso de UI.

## 1. Qué cambia

Antes no existía superficie ejecutable para la pata PC: `docs/research/linux-gaming-wine.md` describe el stack y `docs/guides/arr-stack-games-client.md` describe los saves, pero ninguno entrega un archivo aplicable. Ahora hay tres piezas:

1. `config/arr-stack/launch/pc-titles.spec.json` — datos: un título de Clase A por entrada, con identidad, lanzador, ejecutable, prefix, variables de entorno y perfil de guardado.
2. `scripts/pc-launch-apply.py` — valida, imprime el plan (`--dry-run`), aplica descriptores por `steam_appid`, los vuelve a leer y detecta desvío (`--check`).
3. Esta guía — esquema, comandos, por qué no hay `DAT` y qué sigue sintético.

El aplicador **no lanza juegos**: produce descriptores declarativos que otro consumidor podría ejecutar. No llama a Steam, Heroic, umu ni GOG; no descarga, no instala, no escribe en `media/games` y no toca el vault. La ausencia de UI-click es deliberada (`docs/conventions/runtime-settings-as-code.md`, patrón de spec + apply + readback).

## 2. Esquema

La raíz del JSON lleva `schema_version: 1`, `_why_json` (por qué es dato JSON y no un Kubernetes manifest), `provenance` y `titles`. `provenance.evidence` es `synthetic` o `measured`; `synthetic` exige `measured: false`, y `measured` exige `restore_proof` no vacío — sin prueba de restore no hay admisión de título (T3). Los ids y rutas del fixture son marcadores de posición, no mediciones.

Cada entrada de `titles` usa estos campos:

| Campo | Tipo | Regla |
|---|---|---|
| `id` | string | clave estable y única del manifest |
| `title` | string | nombre legible; no es identidad |
| `igdb_id` | entero > 0 | identidad de catálogo; única en el manifest |
| `steam_appid` | entero > 0 | identidad del entitlement PC; única; nombra el descriptor `steam-<appid>.json` |
| `launcher` | enum | exactamente `Steam`, `Heroic` u `umu` |
| `executable` | ruta absoluta | ejecutable de la build de PC; sin `..` ni espacios; el aplicador **no** comprueba que exista |
| `compatdata` | ruta absoluta | prefix de compatibilidad que contiene los saves; misma restricción de ruta |
| `env.PROTON_ENABLE_WAYLAND` | `"0"` / `"1"` | opt-in: `"0"` = XWayland, `"1"` = Wayland con evidencia; hoy `"0"` en las tres entradas |
| `env.SDL_GAMECONTROLLERCONFIG` | string | mapeo SDL de mando; sin saltos de línea; hoy dato sintético |
| `save_profile` | nombre | referencia al perfil de Ludusavi (T3), no un payload ni una ruta |

`env` admite **sólo** esas dos claves: cualquier otra se rechaza, lo que cierra la puerta a secretos en el manifest. El prefijo sintético de las rutas (`/synthetic/...`) y el VID/PID `ffff` del mapeo son señales explícitas de "no medido", no valores a copiar al host.

## 3. Aplicar, verificar y detectar desvío

Comandos desde la raíz del repo; `--state-dir` apunta al directorio de descriptores y no debe ser una ruta real de juegos:

```sh
python3 scripts/pc-launch-apply.py --state-dir /tmp/pc-launch-state --dry-run
python3 scripts/pc-launch-apply.py --state-dir /tmp/pc-launch-state
python3 scripts/pc-launch-apply.py --state-dir /tmp/pc-launch-state --check
bash scripts/check-doc-links.sh docs/guides/pc-launch-manifest.md
python3 -m unittest discover -s tests/scripts -p 'test_pc_launch_apply.py' -v
```

`--manifest` es opcional y por defecto lee `config/arr-stack/launch/pc-titles.spec.json`. El modo dry run valida e imprime el plan sin crear el directorio de estado. El apply es idempotente: reescribe sólo si el contenido difiere, hace `readback` byte a byte y un segundo apply informa `unchanged=3 ... readback=3` sin tocar inodos ni mtimes. `--check` compara los descriptores contra el manifest; no escribe nada, y `MISSING`/`DRIFT` significan desvío. El aplicador **nunca borra** archivos sobrantes en el directorio de estado: retirar un título es decisión humana separada.

Códigos de salida: `0` éxito o sin desvío; `1` manifest inválido, error de E/S o readback fallido (sin escrituras); `2` uso incorrecto del CLI; `3` desvío detectado por `--check`.

La prueba `tests/scripts/test_pc_launch_apply.py` cubre los cinco casos por interfaz pública: dry run sin disco, apply + readback + idempotencia, desvío y reparación, entradas inválidas sin estado, y ausencia de superficie de red.

## 4. Por qué las builds de PC no usan `DAT`

`DAT` es el manifiesto de integridad de la lane juegos: nombre, tamaño y checksum de archivos de consola (No-Intro, Redump, MAME/FBNeo). No existe ese manifiesto para un instalador comercial de PC, así que meter una build de PC en esa lane produciría una biblioteca no verificable por hash y RomM la scrapearía como plataforma de consola. La SSOT es `docs/guides/arr-stack-acquisition-classes.md`: la Clase A (90,3 % de notables de PS4, 57,4 % de PS3) entra por storefront y corre por Proton/umu; la emulación es el residual. `docs/research/linux-gaming-wine.md` fija el límite: Proton es traducción de API en la capa de reproducción, no un sexto motor, y nunca toca `media/games`.

La identidad de un título PC es IGDB **más** `steam_appid` —no un nombre de archivo ni un checksum—, que es también la citación que el puente PKM (T5) usará. Los saves de Clase A viven en `compatdata/<appid>/pfx/...` y son irreemplazables: `docs/guides/arr-stack-games-client.md` §5bis exige perfil con inventario (Ludusavi), destino `athanor-vault` y prueba de restore antes de liberar espacio. `save_profile` declara la referencia; el payload y la prueba viven fuera de este manifest.

El invariante PanSofía que sirve esta rodaja es la **pregunta de admisión**: un título se admite cuando se pueden nombrar su identidad, su build y su guardado verificable —no cuando el emulador está instalado—. El manifest contesta por escrito sin leer el vault (library-never-reads-vault) y sin duplicar el costo de lectura/almacenamiento de un `DAT` que no existe para PC. La nota de dominio/MOC se construye en T5 citando estos dos ids.

## 5. Pendiente: entradas reales, no fabricadas

Todo lo siguiente sigue **sintético y sin medir**; el fixture sólo prueba el mecanismo, no admite ningún título:

- `igdb_id` y `steam_appid` reales, comprobados contra la ficha del título elegido por el operador;
- ruta real de `executable` y directorio real de `compatdata` (1–3 GB por prefix, nunca en `athanor-media`);
- datos reales de mando: VID/PID y nodo `evdev`/`hidraw` del probe T1 (`upstream:planned/config/arr-stack/input/host-devices.toml`, `upstream:planned/docs/guides/games-input-host-probe.md`) para reemplazar el mapeo SDL `ffff`;
- perfil de guardado real y su prueba de restore T3 antes de cualquier borrado o rotación;
- evidencia de Wayland en este compositor antes de cambiar `PROTON_ENABLE_WAYLAND` a `"1"`.

Tampoco hay aquí medición de Proton/umu sobre Vega 7, ni verificación de anti-cheat por título: ambas son compuertas de `docs/guides/arr-stack-acquisition-classes.md`.

## 6. Fuera de alcance

RPCS3 y shadPS4 quedan excluidos por doctrina (`.agents/skills/arr-games/SKILL.md`); no hay `DAT`, tracker ni descarga; no se escribe en el vault PKM (T5) ni en la biblioteca; no se configuran UIs a clicks; no se invoca `steam`, `umu-run` ni `heroic`; no se guarda ningún secreto ni token en el manifest ni en los descriptores. `docs/conventions/runtime-settings-as-code.md` aporta el patrón general (spec → apply → readback); la definición de esquema de esta rodaja vive íntegramente en esta guía.

## Referencias

- `docs/conventions/runtime-settings-as-code.md` — molde spec → apply → readback → idempotencia.
- `docs/guides/arr-stack-acquisition-classes.md` — SSOT de Clase A frente a Clase B y del límite con la lane `DAT`.
- `docs/research/linux-gaming-wine.md` — stack Proton/umu/Heroic y límite con el arr-stack.
- `docs/guides/arr-stack-games-client.md` — guardados en prefix, Ludusavi y destino `athanor-vault`.
- `docs/conventions/ubiquitous-language.md` — vocabulario canónico; este documento no define términos nuevos.
- `odd/tasks/games-input-launch-pkm-plane.md` — feature doc T1–T5 y dependencias.
