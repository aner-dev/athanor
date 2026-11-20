# Emulador como código — perfil declarativo, applier y smoke de punta a punta

Status: Active (`feat/sdrl-emu-as-code`, base `forgejo/main@7a49e55c`, post-PR #697). Spec: `odd/tasks/sdrl-emu-as-code.md` S2–S6; extensión T2 de `upstream:odd/tasks/games-input-launch-pkm-plane.md` S1-S2-S3-S6.
Convención de origen: `docs/conventions/runtime-settings-as-code.md`. Perfil de firmware por emulador: `docs/guides/sdrl-ingest-pipeline.md` §6. Requisitos por emulador: `docs/research/emulator-requirements-audit.md` §2.

Este documento describe **cómo se opera** la configuración de emulador como código: qué archivo declara qué, quién lo aplica, cómo se detecta el drift, cómo se prueba por efecto que el emulador arranca y cómo se prueba que el estado irreversible se recupera de un backup. No provee firmware, no transporta BIOS, no versiona ni un byte de consola y no mueve saves al corpus.

## 1. Qué es, en una línea

**Un perfil TOML en el repo declara las claves exactas que la casa posee, un applier idempotente las mergea en el `settings.ini` real sin tocar el resto, `--check` convierte esa intención en un gate de drift, y un smoke ordena firmware → config → arranque para probar la cadena entera por efecto, no por nombre de archivo.**

La regla de la convención se aplica literal acá: **declarado como data, aplicado por script, nunca tildado en la UI**. Un ajuste que sólo existe en una ventana de DuckStation no tiene revisor, no se reproduce después de un rebuild y no sobrevive a un borrado de config.

Las cinco piezas, con dueño único cada una (T2 agrega dos perfiles; no cambia ningún dueño):

| Pieza | Ruta | Qué posee | Qué nunca hace |
|---|---|---|---|
| **Perfil** | `config/arr-stack/emu/duckstation.toml`, `config/arr-stack/emu/pcsx2.toml`, `config/arr-stack/emu/dolphin.toml` | la lista `[meta] managed_keys` y los valores de esas claves; es la superficie de review | no escribe nada, no conoce el host, no descarga firmware |
| **Applier** | `scripts/emu-apply.py` | el merge quirúrgico sobre `settings.ini`, el backup one-time, la escritura atómica y el readback | no crea el config dir ni el `settings.ini`, no toca claves fuera de `managed_keys`, no escribe archivos de BIOS |
| **Firmware** | `scripts/sdrl.py firmware --source openbios-mit` (adaptador `scripts/sdrl_openbios.py`) | traer y verificar el OpenBIOS MIT al directorio `bios/` del config dir, con procedencia al lado | no entra al corpus de ROMs, no versiona el binario, no lo escribe el applier |
| **Smoke** | `scripts/emu-smoke.sh` | el orden firmware → config → arranque y el veredicto de los tres | no reimplementa ninguno de los tres pasos: los compone y nombra el hueco |
| **Prueba de restore** | `scripts/emu-restore.sh` | backup → mutación → restore → sha256 sobre una fixture sintética de `/config` (BIOS, memcard, save-state) | no abre la config real, no lee ROMs, no escribe `media/games`, no prueba un disco real |

## 2. El perfil: data, con lista explícita de claves

El perfil de DuckStation declara tres cosas y nada más:

```toml
[meta]
name = "duckstation"
target = "settings.ini"           # el archivo que el applier edita dentro del config dir
firmware_source = "openbios-mit"  # informativo: el firmware lo deja sdrl.py, no este perfil
managed_keys = [ "BIOS/PathNTSCJ", "BIOS/PathNTSCU", "BIOS/PathPAL", ... ]

[BIOS]
PathNTSCJ = "openbios.bin"        # rutas relativas al `bios/` del config dir
PathNTSCU = "openbios.bin"
PathPAL   = "openbios.bin"
```

Tres decisiones que el archivo hace explícitas:

- **`managed_keys` es el contrato, no una sugerencia.** El applier rechaza una clave declarada sin valor y nunca escribe una clave que no esté en esa lista. Agregar una clave al perfil es agregar una clave al contrato; el diff lo muestra.
- **Las tres regiones apuntan al mismo firmware libre (S4).** NTSC-J, NTSC-U y PAL usan `openbios.bin`: es la fuente habilitada del registry (`openbios-mit`, `source_type=author_license`, MIT de los contribuidores de PCSX-Redux). El perfil declara **rutas**, no bytes.
- **El firmware no se versiona.** El perfil lo nombra; el binario lo deja el registry SDRL en `<config>/bios/openbios.bin` con su `.provenance.json` al lado, y esa procedencia vive en el host porque el archivo no entra al repo.

Un perfil nuevo para otro emulador es el mismo archivo con otro `[meta] name`/`target` y otras `managed_keys`: el applier no tiene lógica por emulador, la tiene el perfil (§7).

### 2.1. Los tres perfiles de hoy (T2)

| Perfil | `target` + config dir | Estado de la verdad |
|---|---|---|
| DuckStation | `settings.ini` en `<home>/.config/duckstation` | **medido**: 9 claves gestionadas y smoke 3/3 verde con firmware verificado + arranque real
| PCSX2 | `PCSX2.ini` en `<home>/.config/PCSX2/inis` | **doc-derived / unmeasured**: el destino sale de la documentación del repo, no de un PCSX2.ini observado en este host |
| Dolphin | `Dolphin.ini` en `<home>/.config/dolphin-emu` | **doc-derived / unmeasured**: igual que PCSX2, sin medición del archivo real |

Los dos perfiles nuevos lo declaran en `[meta]`, no en prosa: `documented_target` guarda la ruta documentada completa, `target_provenance = "doc-derived"` y `target_verification = "unmeasured"`. Sus `managed_keys` son **marcadores de andamiaje** (`Scaffold/Engine`, `Scaffold/TargetProvenance`) para ejercitar el molde compartido sobre una fixture sintética: **no son claves medidas de un ini real** y no se deben aplicar a la config del host hasta la prueba de host (§8). Reemplazarlas por claves verificadas es trabajo posterior, no un cambio silencioso de este perfil.

`home_config_dir` es la única clave nueva de `[meta]` que el applier interpreta: es la ruta relativa al `--home` donde vive el `target`. Si falta, el default sigue siendo `.config/duckstation`, así que el perfil verde de nueve claves no cambió. La validación rechaza rutas absolutas, `~` y `..`. Un `--config-dir` explícito gana siempre.

### 2.2. Input: placeholders, no configuración aplicada

Los tres perfiles tienen una tabla `[input]` **fuera de `managed_keys`**:

```toml
[input]
status = "unmeasured"
device_map = "upstream:planned/config/arr-stack/input/host-devices.toml"

[input.controller_1]
status = "unmeasured"
device_map = "upstream:planned/config/arr-stack/input/host-devices.toml"
device_id = "unmeasured"
evdev_node = "unmeasured"
```

Es data, no promesa: `device_map` apunta al mapa que T1 debe producir en otro worktree (`upstream:planned/config/arr-stack/input/host-devices.toml`; contrato en `upstream:planned/docs/guides/games-input-host-probe.md`). No hay VID/PID, nodo evdev/hidraw ni valor de mapeo inventado: cada ranura dice `unmeasured`. El applier ignora `[input]` y **rechaza con exit 2** cualquier valor de `managed_keys` que contenga `unmeasured` como palabra discreta —con cualquier capitalización, espacios circundantes o contexto (`controller unmeasured`, `unmeasured device`)—, para que un placeholder nunca se escriba en un ini real. Ninguna clave `input/*` entró en el contrato de nueve claves de DuckStation.

## 3. El applier: merge quirúrgico, backup one-time, readback

```sh
python3 scripts/emu-apply.py                      # aplicar al config real (DuckStation)
python3 scripts/emu-apply.py --check               # 0 sin drift · 3 con drift
python3 scripts/emu-apply.py --home /tmp/h --config-dir /tmp/h/.config/duckstation
python3 scripts/emu-apply.py --profile config/arr-stack/emu/duckstation.toml

# Perfiles nuevos: `--profile` elige el target; `home_config_dir` elige el config dir.
python3 scripts/emu-apply.py --profile config/arr-stack/emu/pcsx2.toml --home /tmp/h
python3 scripts/emu-apply.py --profile config/arr-stack/emu/pcsx2.toml --home /tmp/h --check
python3 scripts/emu-apply.py --profile config/arr-stack/emu/dolphin.toml --home /tmp/h
python3 scripts/emu-apply.py --profile config/arr-stack/emu/dolphin.toml --home /tmp/h --check
```

Cuatro invariantes, cada una con su consecuencia:

- **Merge por líneas, no round-trip por parser.** Se editan líneas del `settings.ini`, así que comentarios, orden, espaciado y secciones ajenas quedan byte por byte. La trampa que evita: `configparser` reescribe el archivo entero y convierte un ajuste de tres claves en un diff de doscientas líneas sobre un archivo que no es nuestro (S3).
- **Backup one-time `<settings.ini>.bak-<UTC>` antes de la primera escritura gestionada.** Si ya existe cualquier `.bak-*`, no crea otro: la segunda corrida no acumula backups y el estado original queda a mano una sola vez.
- **Escritura atómica** (temporal en el mismo directorio + `os.replace`): un fallo no deja un `settings.ini` a medio escribir.
- **Verificación por readback**: después de escribir, relee el archivo desde el disco y compara contra el perfil. Un mismatch no se reporta como éxito.
- **El placeholder no cruza la frontera (T2)**: `[input]` se ignora y el token `unmeasured` en cualquier valor de `managed_keys` es error de perfil (exit 2), incluso con otra capitalización o como palabra dentro de una frase. Lo que no está medido no se convierte en configuración escrita.
- **El config dir lo dice el perfil (T2)**: `home_config_dir` sólo acepta rutas relativas y seguras bajo `--home`; `--config-dir` explícito gana y los tests cubren ambos perfiles nuevos con apply → check → drift.

Nunca crea el config dir ni el `settings.ini`. Es deliberado: esos dos los crea DuckStation en su primera ejecución, y un applier que los inventa estaría declarando una config que el emulador nunca escribió. Sin config dir, el veredicto es exit 4 y una frase que dice qué hacer (`ejecutá DuckStation una vez`).

Códigos de salida del applier, que son el contrato del smoke:

| Exit | Significado | Quién lo consume |
|---|---|---|
| 0 | aplicado, o `--check` sin drift | smoke: `[config] PASS` |
| 2 | uso inválido o perfil inválido | smoke: `config-check-failed` |
| 3 | drift (`--check`) o readback que no coincide | smoke: `config-drift` |
| 4 | falta el config dir o el `settings.ini` | smoke: `config-missing` |

```sh
$ python3 scripts/emu-apply.py --check
drift BIOS/PathNTSCJ: <missing> != openbios.bin
drift BIOS/PathNTSCU: <missing> != openbios.bin
drift BIOS/PathPAL: <missing> != openbios.bin
drift GPU/ResolutionScale: 1 != 2
drift MemoryCards/Card1Type: PerGameTitle != Shared
drift MemoryCards/Directory: <missing> != /home/aner/.config/duckstation/memcards
emu-apply: drift in 6 of 9 managed keys (/home/aner/.config/duckstation/settings.ini)
```

Esa salida es la del host el 2026-11-19 y **es el estado esperado antes de aplicar**: la config real se tildó a mano en la UI y todavía no pasó por el applier. `--check` es de sólo lectura, así que se puede correr cuando se quiera.

## 4. El smoke: proof de restore + firmware → config → arranque (S5)

```sh
scripts/emu-smoke.sh                                  # contra el config real
scripts/emu-smoke.sh --home /tmp/h                    # contra un home de test
scripts/emu-smoke.sh --config-dir /tmp/h/.config/duckstation --skip-boot
bash scripts/emu-restore.sh --artifacts "$(mktemp -d)"  # round-trip sintético, suelto

# Andamiaje por motor (T2): NO emite veredicto 3/3 mientras falte hardware medido.
bash scripts/emu-smoke.sh --engine duckstation --home "$(mktemp -d)"
bash scripts/emu-smoke.sh --engine pcsx2 --home "$(mktemp -d)"
bash scripts/emu-smoke.sh --engine dolphin --home "$(mktemp -d)"
```

Sin `--engine` el contrato de DuckStation queda intacto: los mismos tres chequeos, el mismo `3/3 PASS` y el mismo restore fuera del conteo. Con `--engine` (incluso `duckstation`) entra el **andamiaje T2**: el smoke elige el perfil del motor, corre el chequeo de config con `--profile` y ejecuta el controller check. Éste lee `input.status`/`input.device_map` del perfil y, sin VID/PID medido, declara `controller-unmeasured` con exit 4. **Nunca imprime `[controller] PASS`.** El arranque sin imagen real se declara `boot-image-missing`; el firmware de PCSX2 se declara `firmware-unverified` (BIOS de consola, sin fetch ni procedencia comprobada). Un 4 acá es evidencia del hueco, no un smoke casi verde.

El smoke corre primero `emu-restore.sh` con artifacts en su propio scratch. Es una prueba del mecanismo de recuperación del estado irreemplazable, **no un cuarto chequeo**: se reporta como una línea `[restore]` aparte y el veredicto sigue siendo `3/3 PASS` cuando los tres chequeos pasan. Si el round-trip falla, el smoke declara `restore-roundtrip-failed` y sale 4.

Tres chequeos **en orden**, porque cada uno es prerequisito del siguiente: sin firmware no tiene sentido preguntar por la config, y sin config aplicada el arranque prueba otra cosa.

| # | Chequeo | Cómo se prueba | Hueco si falla |
|---|---|---|---|
| 1 | firmware | `<config>/bios/openbios.bin` presente, **524288 bytes** y firma `OpenBIOS` en `0x78`; si falta, `sdrl.py firmware --source openbios-mit --destination …` | `firmware-fetch-failed`, `firmware-unexpected-size`, `firmware-bad-signature` |
| 2 | config aplicada | `emu-apply.py --check` (exit 3 = drift, 4 = config ausente) | `config-drift`, `config-missing`, `config-check-failed`, `applier-missing` |
| 3 | arranque | `xvfb-run -a timeout 25 duckstation-qt`, capturando stdout/stderr; un `timeout` cumplido con la ventana viva es lo esperado | `boot-no-bios` (emitió `No BIOS image found`), `boot-failed`, `boot-emulator-missing`, `boot-no-display`, `boot-skipped` |

Reglas del smoke, cada una por una razón concreta:

- **Verifica la identidad del firmware, no su existencia.** Un `openbios.bin` de 1000 bytes o sin la firma en `0x78` no es el OpenBIOS canónico, y DuckStation no lo reconocería: es exactamente la comparación que hace `src/core/bios.cpp` (tamaño + firma, no MD5). Un archivo presente con identidad equivocada es un hueco declarado, **nunca** un re-fetch silencioso que tape el problema.
- **Un `--skip-boot` no aprueba nada.** Se reporta como `boot-skipped` y el exit es 4: la cadena no está probada de punta a punta, y decirlo es más útil que un verde parcial.
- **`xvfb-run` va primero aunque haya `DISPLAY`.** Un smoke no abre ventanas en el escritorio del operador ni depende del backend de video del host; sin `xvfb-run`, el `DISPLAY` real es la única forma de ejercitarlo.
- **El aislamiento del home incluye los XDG.** Un `--home` de test exporta `HOME`, `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_CACHE_HOME` y `XDG_STATE_HOME` bajo ese home: **DuckStation ignora `HOME` cuando `XDG_CONFIG_HOME` existe**, y un `HOME` solo habría hecho que el ensayo escribiera en la config real del operador (medido en esta slice, §8). Sin `--home`, el script lo avisa y usa el entorno tal cual.
- **Exit 0 sólo con los tres y el restore sintético.** Cualquier hueco deja exit 4 con id y detalle. Un 4 no es "casi verde".
- **El controller check del andamiaje no inventa dispositivos (T2).** Sólo existe cuando se pide `--engine`, nunca se cuenta en el 3/3 y siempre termina en `controller-unmeasured` o `controller-device-missing` mientras no haya medición de T1. Un `PASS` de controlador sin dispositivo sería un verde fabricado.

Salida real de una corrida completa contra un home de test (2026-11-19):

```text
emu-smoke: config dir /tmp/t/.config/duckstation · home /tmp/t
emu-smoke: XDG_CONFIG_HOME efectivo /tmp/t/.config

emu-smoke: proof de restore sintético (no cuenta en el 3/3)
    emu-restore: fixture sintética config/ (BIOS, memcard, save-state), sin config real ni media/games
    [restore] PASS backup → mutación → restore: 3/3 archivos byte-idénticos (sha256)
    emu-restore: prueba el mecanismo; no prueba un BIOS, un save-state ni un disco reales

[firmware] PASS /tmp/t/.config/duckstation/bios/openbios.bin (524288 bytes, firma OpenBIOS en 0x78)
[config] PASS emu-apply.py --check sin drift en /tmp/t/.config/duckstation
    emu-apply: no drift (9 managed keys match /tmp/t/.config/duckstation/settings.ini)
[boot] xvfb-run -a · rc=124 · 28s (timeout 25s)
[boot] líneas de BIOS/arranque observadas: ninguna
[boot] PASS arrancó 28s bajo xvfb-run -a sin emitir 'No BIOS image found'

emu-smoke: 3/3 PASS — firmware presente, config aplicada y arranque limpio
```

## 5. Qué prueba cada chequeo, y qué no

| Chequeo | Prueba | **No** prueba |
|---|---|---|
| restore (`[restore]`, fuera del 3/3) | que un backup de la fixture sintética de `/config` sobrevive a mutación y restaura los tres archivos byte a byte | que un BIOS, un memcard o un save-state **reales** sean recuperables; que exista una copia offsite (ADR-129 §4) |
| firmware | que el byte-source libre declarado está en el lugar donde DuckStation lo busca y con la identidad que el proyecto exige | que ese firmware arranque un título retail (`docs/guides/sdrl-ingest-pipeline.md` §9) |
| config | que el `settings.ini` coincide **clave por clave** con el perfil, leído por la interfaz pública del applier | que el emulador haya releído la config: un proceso que arrancó antes de la escritura sigue con la vieja (`docs/til/2026-11-15-env-applies-at-container-start.md`, mismo mecanismo) |
| arranque | que el binario arranca en este host, sin `DISPLAY` y sin emitir `No BIOS image found` | que cargue un BIOS y emule: **sin imagen de disco, DuckStation no intenta arrancar un juego y por lo tanto no abre el BIOS** (§8) |
| controller (`--engine`, fuera del 3/3) | que el perfil declare `input.status` y un `device_map`, y que el hueco se nombre cuando no hay medición | que un joystick esté conectado, que su VID/PID corresponda al mapa o que el mapeo funcione en un título: nada de eso se mide hoy (§8) |

La fila de config es la que más fácil se lee mal: el smoke corre `--check` y el boot en la misma corrida, pero el orden de la corrida (config antes de boot) es lo que hace que el boot vea la config recién aplicada. Correr el applier después del smoke deja un verde que describe el pasado.

### 5.1. Irreemplazable: vive en `/config`, nunca en `media/games`

BIOS/firmware, save-states, tarjetas de memoria y la DB con estado de RomM son **irreemplazables** (clase `irreplaceable`, ADR-129 §4): no se re-descargan, no se regeneran desde un DAT y por eso llevan Retain + snapshots **y** la lane `athanor-vault`. `media/games`, en cambio, es el corpus re-scrapeable del writer único DAT; RomM lo monta RO por `subPath` y lo único que escribe de esa pata va a su `/config` por API (`docs/guides/arr-stack-games-client.md` §5bis).

Consecuencia operativa: **ningún BIOS ni save-state debe vivir bajo `media/games`**, aunque el juego sí esté ahí. Un reconciliador DAT puede reclamar ese subárbol y no tiene manera de distinguir un save de un artefacto derivado; mezclar las dos clases es el error que ADR-129 §4 prohíbe. La prueba de restore respeta el límite por construcción: su fixture es sintética y `emu-restore.sh` rechaza con exit 2 cualquier `--artifacts` bajo `media/games`.

## 6. Verificación (el molde, en cuatro comandos)

```sh
python3 -m unittest discover -s tests/scripts -v # suite completa (applier + perfiles + andamiaje)
python3 scripts/emu-apply.py --check            # 0 sin drift · 3 con drift · 4 sin config
bash scripts/emu-restore.sh --artifacts "$(mktemp -d)"  # round-trip byte-idéntico
scripts/emu-smoke.sh --home "$(mktemp -d)"      # cadena completa contra un home descartable
scripts/emu-smoke.sh                            # la misma cadena contra el config real
bash scripts/emu-smoke.sh --engine pcsx2 --home "$(mktemp -d)"  # 4 con huecos, sin PASS fingido
bash scripts/check-doc-links.sh docs/guides/emu-config-as-code.md  # contrato de docs de T2
```

El smoke contra el config real es el que cierra el trabajo de host: es el único que dice que **esa** config, la que el operador usa para jugar, está aplicada y arranca. Los tests del applier (`tests/scripts/test_emu_apply.py`) cubren el merge y el backup con fixtures sintéticos, sin tocar la config de nadie.

## 7. Cómo el molde se repite (S6)

El molde son tres artefactos y una regla. Lo que cambia por emulador es **el archivo objetivo, la carpeta de firmware y qué se puede verificar por efecto**:

```text
config/arr-stack/emu/duckstation.toml    # perfil medido (S2): 9 claves + smoke 3/3
config/arr-stack/emu/pcsx2.toml          # andamiaje T2: target doc-derived/unmeasured
config/arr-stack/emu/dolphin.toml        # andamiaje T2: target doc-derived/unmeasured

# RPCS3 no tiene perfil: su config es YAML y PS3 queda fuera de alcance (tabla abajo).
```

| Emulador | Archivo objetivo del applier | Firmware | ¿Molde aplicable? | Qué bloquea hoy |
|---|---|---|---|---|
| **DuckStation** (PS1) | `~/.config/duckstation/settings.ini` | **sí**, OpenBIOS MIT descargable y verificable | **sí, implementado** | nada estructural; ver §8 |
| **PCSX2** (PS2) | `~/.config/PCSX2/inis/PCSX2.ini` | **sí**, BIOS de consola (OpenPS2BIOS sólo llega al menú) | **andamiaje**: el perfil existe y el applier se ejerce en fixture; el paso firmware sigue siendo del operador, sin fetch | target doc-derived/unmeasured; faltan claves reales medidas, BIOS con procedencia verificada y dispositivo medido |
| **Dolphin** (GC/Wii) | `~/.config/dolphin-emu/Dolphin.ini` | **no** (la *common key* está en el árbol) | **andamiaje**: el perfil existe y el applier se ejerce en fixture; firmware `n/a` declarado | target doc-derived/unmeasured; faltan claves reales medidas y dispositivo medido |
| **gopher64** (N64) | su config en `~/.config/gopher64/` | **no** | **sí**: perfil + applier + boot, sin paso firmware | nada de firmware; el archivo objetivo hay que verificarlo en el host |
| **RPCS3** (PS3) | `~/.config/rpcs3/config.yml` (**YAML**, no INI) | **sí**, `PS3UPDAT.PUP` de vendor | **parcial**: el applier es de líneas `Seccion/Clave` sobre INI | el target es YAML: necesita otro modo de merge (parser con preservación), no otro perfil |

Lo que **no** cambia: el perfil es data y se revisa como diff; el applier es idempotente con `--check`; el smoke ordena los pasos y falla cerrado con huecos nombrados. Lo que **sí** cambia: RPCS3 rompe la suposición "INI con `Seccion/Clave`" — es la única fila que pide código nuevo, y por eso está marcada parcial en vez de "igual".

## 8. Huecos declarados

- **La distribución del OpenBIOS es el tarball de Canoeboot (resuelto 2026-11-19).** El `.bin` suelto no existe en el repo de PCSX-Redux (medido: 404 en `raw/main`); la fuente viva es `rsync.canoeboot.org/26.11rev12/roms/canoeboot-26.11rev12-pcsx-redux-default.tar.xz`, y el adaptador lee el miembro in-memory (sin extraer paths del archivo al filesystem). Medido en este host: fetch → `VERIFIED` (524288 bytes, firma en `0x78`) y provenance al lado. Anomalía de provenance declarada: el `.sha256` que Canoeboot publica para ese tarball **no matchea** el tarball servido (dos descargas idénticas, hash propio `11f6988e…`, declarado `c4b8303f…`); por eso la identidad del adaptador es tamaño + firma del `.bin`, nunca el hash del contenedor.
- **Sin imagen de disco, el chequeo de arranque es evidencia negativa.** DuckStation abre el BIOS cuando va a emular un título; con la ventana principal y sin juego no emite `No BIOS image found` aunque no haya BIOS. Medido: un home con `bios/` vacío y el `settings.ini` real tampoco produjo esa línea en 25s. El chequeo prueba "arranca y no se queja"; la prueba fuerte —arrancar un disco y ver el log del BIOS— necesita una imagen del operador. **La prueba real con disco sigue bloqueada por media ajena al repo y se deja como bloqueo documentado, nunca como PASS simulado.** El `[restore]` sintético tampoco la reemplaza: prueba el mecanismo de backup, no un BIOS ni un save reales.
- **`duckstation-nogui` no existe en este host** (verificado): el smoke usa `duckstation-qt` bajo `xvfb`, que es el binario que el paquete provee. Un binario headless cambiaría el costo del chequeo, no su veredicto.
- **El ensayo con `--home` escribió una vez en la config real, y por eso el script ahora exporta los XDG.** Antes de la corrección, `HOME=<tmp>` no alcanzaba: `XDG_CONFIG_HOME` estaba seteado en el entorno y DuckStation lo respeta por encima de `HOME`, así que un arranque de ensayo reescribió `~/.config/duckstation/settings.ini` (9847 → 9958 bytes, claves por defecto del propio emulador, ninguna del perfil: el drift siguió en 6 de 9). Con `XDG_*` redirigidos el ensayo no toca la config real (verificado por mtime antes/después). El backup del applier no intervino: no hubo escritura del applier.
- **El smoke no aplica: verifica.** Aplicar es `python3 scripts/emu-apply.py` sin `--check`. Un smoke que aplicara en silencio convertiría el gate en un mutador.
- **PCSX2 y Dolphin existen como andamiaje, no como perfil medido (T2).** Sus target vienen de la fila de §7 (a su vez de `docs/research/emulator-requirements-audit.md` §2 y `docs/guides/sdrl-ingest-pipeline.md` §6), no de un `PCSX2.ini`/`Dolphin.ini` observado en este host. gopher64 y RPCS3 siguen sin perfil. La prueba de host pendiente es, en orden: (1) T1 conecta el adaptador PS2 y el DS4 (USB y Bluetooth) y registra VID/PID, nodo `evdev`/`hidraw` y el comando exacto de observación; (2) se arranca PCSX2 y Dolphin una vez para confirmar que los targets documentados aparecen en el home real y se reemplazan los marcadores `Scaffold/*` por claves medidas; (3) se comprueba la BIOS de PS2 con procedencia declarada por el operador; (4) se corre el smoke con un título real y el dispositivo medido. Hasta entonces, `controller-unmeasured`, `firmware-unverified` y `boot-image-missing` son la verdad, no un PASS pendiente de escribir.

## 9. Contrato de documentación de T2 (S6)

- **Qué cambió:** dos perfiles nuevos (PCSX2, Dolphin) con el mismo molde `[meta]`/`target`/`managed_keys`, `home_config_dir` en el applier, tablas `[input]` con placeholders `unmeasured` en los tres perfiles y el `--engine` del smoke con controller check de hueco explícito.
- **Qué comando verifica:** `python3 -m unittest discover -s tests/scripts -v`, `bash scripts/emu-smoke.sh --engine pcsx2 --home "$(mktemp -d)"` (y `dolphin`) y `bash scripts/check-doc-links.sh docs/guides/emu-config-as-code.md`.
- **Qué queda sintético:** los targets de los perfiles nuevos, sus `Scaffold/*` managed keys, los placeholders de controlador, la fixture del smoke y la prueba de restore. Ninguno es medición de hardware ni prueba con disco real.
- **Qué está fuera de alcance:** VID/PID y nodos de dispositivo; medición de mapeo en un título; BIOS de PS2; imágenes de juego; RPCS3/shadPS4 (PS3/PS4 emulation queda excluida por doctrina); y cualquier cambio en la config real del operador.

## 10. Referencias

- `docs/conventions/runtime-settings-as-code.md` — la convención que este documento instancia (data + applier idempotente + verificación por efecto).
- `docs/guides/sdrl-ingest-pipeline.md` §6 — perfiles de firmware por emulador y qué archivo lee cada uno.
- `docs/guides/rom-acquisition.md` — el motor de procedencia del que cuelga la fuente `openbios-mit`.
- `docs/research/emulator-requirements-audit.md` §2 — qué exige cada emulador para arrancar, con la cita de cada proyecto.
- `docs/research/emulator-bios-and-media-prep.md` — verificación por CLI por emulador y contenedores.
- `docs/til/2026-11-15-env-applies-at-container-start.md` — por qué un proceso que arrancó antes de un cambio no prueba el cambio.
- `docs/adr/129-arr-stack-games-leg.md` §4 — clase `irreplaceable`: por qué BIOS y saves tienen vault y no son media.
- `docs/guides/arr-stack-games-client.md` §5bis — el plano de saves cruza el corte hacia `/config` por API, nunca hacia `media/games`.
- `odd/tasks/sdrl-emu-as-code.md` — el plan de la lane (S1–S6).
- `upstream:odd/tasks/games-input-launch-pkm-plane.md` — spec T2 (S1-S2-S3-S6) de esta extensión.
- `upstream:planned/docs/guides/games-input-host-probe.md` — contrato del probe que debe producir el device map que hoy sólo se nombra como placeholder.
