# Procedimiento de restauración de guardados, BIOS y prefixes — contrato sintético (T3)

Status: Active contract (`feat/arr-stack-videogames`; T3 de `odd/tasks/games-input-launch-pkm-plane.md`, S4-S6). Es la interfaz ejecutable del plano de guardado: **cómo se demuestra que una copia restaura antes de admitir un título o de liberar espacio**. No es evidencia real: acá no hay BIOS real, tarjeta real, prefix real, título real ni acceso a cluster. El manual del operador sigue siendo [arr-stack-games-client.md](arr-stack-games-client.md); este documento sólo desarrolla su compuerta de guardado.

## 1. Qué cambia (S6)

1. Las fuentes se declaran como datos en `config/arr-stack/saves/save-sources.toml`: tres directorios de configuración retro (DuckStation, PCSX2, Dolphin) y un prefix `compatdata/<appid>/pfx/` de PC.
2. `scripts/verify-save-restore.sh` ejecuta el ciclo **backup → mutación → restore → comparación byte a byte** contra un fixture sintético aislado.
3. El destino declarado es `athanor-vault` para cada fuente. `athanor-media` y cualquier ruta bajo `media/games` se rechazan **antes del primer write**.
4. `tests/scripts/test_verify_save_restore.sh` prueba el contrato por la interfaz pública: exit code, stdout y stderr exactos, bytes restaurados y ausencia de writes en los casos rechazados.

Nada de esto es un cambio de GitOps: no hay manifiesto, PVC, bucket ni Secret nuevos. Es un procedimiento y una prueba, no una reconciliación.

## 2. Invariante PanSofía que sirve (S4)

- **Irreplaceable lifecycle:** BIOS, tarjetas de memoria, save-states y prefixes no se re-adquieren por hash ni se re-bajan. Pertenecen a la clase `irreplaceable` de ADR-129 y llevan Retain + snapshots **y** la lane `athanor-vault` (`docs/adr/129-arr-stack-games-leg.md`, `docs/adr/131-longhorn-lifecycle-classes.md`). `athanor-media` es la clase re-descargable y queda fuera.
- **Admission question:** un título entra porque una pregunta de dominio lo cita, no porque quepa; la respuesta no vale si el guardado no puede restaurarse.
- **Reading/storage cost:** el guardado tiene presupuesto propio —los save-states y los prefixes pesan aunque el juego se borre—, así que la compuerta también gobierna la liberación de espacio.
- **Library-never-reads-vault:** el catálogo posee P0/P1 y el vault posee P3/P4; RomM sincroniza guardados por API hacia `/config`, nunca hacia `media/games`. La biblioteca nunca lee el vault.
- El grafo dominio/MOC de T5 no se toca acá; T3 sólo entrega la garantía de estado sobre la que ese grafo puede citar un título.

## 3. Fuentes declaradas como datos

| `id` | `family` | Motor | `path` declarado | Bytes sintéticos por fuente |
|---|---|---|---|---|
| `duckstation-retro` | `retro` | DuckStation | `~/.config/duckstation/` | `synthetic-bios.bin`, `fixture-card.mcr`, `fixture-title.sstate` |
| `pcsx2-retro` | `retro` | PCSX2 | `~/.config/PCSX2/` | `PCSX2-synthetic.ini`, `fixture-card.mcr`, `fixture-title.sstate` |
| `dolphin-retro` | `retro` | Dolphin | `~/.config/dolphin-emu/` | `Dolphin-synthetic.ini`, `fixture-card.raw`, `fixture-title.sstate` |
| `pc-proton-prefix` | `pc` | Proton/umu | `~/Games/compatdata/<appid>/pfx/` | `synthetic-save.dat`, `config.ini`, `synthetic-state.dat` |

`~` se resuelve bajo `--fixture-root/home` y `<appid>` se sustituye por el `appid` del TOML (`000000`, sintético). Las rutas absolutas, los segmentos `..` y cualquier secuencia `media/games` se rechazan en validación. El nombre `fixture-title` no identifica ningún juego: es un marcador de posición.

En producción el sincronizador por juego es **Ludusavi** para PC y la sincronización de guardados de **RomM** (WebDAV) para emuladores; este contrato no invoca ninguno de los dos. El verifier prueba el contrato de bytes, no la integración con esas herramientas.

## 4. Comandos exactos

Prueba de órbita sintética (no toca el home real):

```bash
FIXTURE="$(mktemp -d)"
bash scripts/verify-save-restore.sh --config config/arr-stack/saves/save-sources.toml --fixture-root "$FIXTURE"
```

Salida observada (extracto de las líneas de fase y cierre):

```text
verify-save-restore: config=schema1 destination=athanor-vault appid=000000
verify-save-restore: backup duckstation-retro family=retro files=3 destination=athanor-vault
verify-save-restore: mutation marker=RESTORE-PROBE-BYTES files=12
verify-save-restore: restore pc-proton-prefix family=pc files=3/3 byte-identical
PASS: 4/4 sources, 12/12 files byte-identical after synthetic mutation; no title admitted, no space released
```

Contrato de prueba y enlaces, con los dos comandos de verificación del task:

```bash
bash tests/scripts/test_verify_save_restore.sh
bash scripts/check-doc-links.sh docs/guides/arr-stack-games-client.md docs/guides/games-save-restore-procedure.md
```

El directorio `$FIXTURE` queda fuera del worktree y el script de prueba borra el suyo al terminar. No se limpia automáticamente el directorio que crea el operador: su inspección y borrado quedan bajo su control.

## 5. Cómo se prueba la recuperación

1. **Backup:** para cada `id` se escriben los bytes `synthetic:<id>:<ruta-relativa>` dentro de `--fixture-root/home`, se copian a `--fixture-root/vault/athanor-vault/<id>/` y se registra un `manifest.sha256` relativo al directorio de origen.
2. **Mutación:** se agrega `RESTORE-PROBE-BYTES` a cada archivo y `cmp` confirma que el archivo ya no es idéntico al backup; una mutación que no cambiara bytes se considera fallo.
3. **Restore:** se copia el backup sobre el origen, se compara con `cmp` y se verifica el manifiesto con `sha256sum -c --status`. Sin los 12/12 archivos byte-idénticos no hay `PASS`.
4. **Fail closed:** el test reescribe el TOML en un directorio temporal y exige exit 1, stdout vacío, stderr exacto y cero writes para tres casos: una fuente bajo `media/games`, una fuente con `destination = "athanor-media"` y una fuente con `path` absoluto.

La prueba pasa por la interfaz pública (`--config`, `--fixture-root`, `--appid`); no lee estado interno ni depende de un commit.

## 6. Compuerta de admisión y liberación de espacio

**Sin restauración verificada no se admite ningún título y no se libera espacio.** La verificación del fixture es precondición de la competencia, no un informe posterior: demuestra que el contrato de backup/restore existe y que una ruta prohibida no puede colarse. Para un título real, la compuerta se cierra sólo con el procedimiento de la sección 7 ejecutado sobre BIOS, estado y prefix reales.

Si el backup falla, el juego se queda y el espacio se libera en otro lado. El guardado no se mueve a `athanor-media` para ahorrar coste: eso rompería la clase `irreplaceable`.

## 7. Evidencia real pendiente (explícita)

Todo lo de abajo **sigue pendiente y no está probado por este slice**:

- BIOS real de PS1/PS2 aportada por el operador: ni los bytes ni su obtención están en el repo.
- Tarjeta de memoria y save-state reales de un título retro elegido por el operador, con arranque real del juego.
- Prefix `compatdata/<appid>/pfx/...` real de una build de PC con `appid` real, con backup/restore real vía Ludusavi y arranque real de ese título.
- Escritura real en `athanor-vault`, sincronización RomM WebDAV y verificación en cluster: este trabajo no tiene acceso a cluster ni realiza writes remotos.
- Conexión con T2 (profiles de input ya medidos), T4 (`upstream:planned/docs/guides/pc-launch-manifest.md`) y T5 (nota atómica y MOC).

El verifier prueba la forma del contrato con 12 archivos falsos; no prueba que un guardado de 60 horas vuelva.

## 8. Fuera de alcance

- No instala motores, no escribe perfiles de input, no aplica manifiestos de lanzamiento y no crea notas del vault.
- No hay instrucciones de UI: todo lo reproducible acá es dato en TOML o un comando.
- No cubre RPCS3 ni shadPS4: PS3/PS4 se juegan en su build de PC, no por emulación, según la doctrina vigente.
- No redefine términos: los canónicos están en `docs/conventions/ubiquitous-language.md`.

## Referencias

- [arr-stack-games-client.md](arr-stack-games-client.md) — manual del operador y corte renderer/catálogo.
- `config/arr-stack/saves/save-sources.toml` — SSOT de las fuentes y del destino `athanor-vault`.
- `scripts/verify-save-restore.sh` — procedimiento ejecutable.
- `tests/scripts/test_verify_save_restore.sh` — prueba de contrato y de fail-closed.
- `docs/adr/129-arr-stack-games-leg.md` — clase `irreplaceable` y lane vault.
- `docs/adr/131-longhorn-lifecycle-classes.md` — snapshots y offsite por clase.
- `upstream:homelab.feat-sdrl-emu-as-code/docs/guides/emu-config-as-code.md` — vecino de T2; se cita como otro worktree, no se edita acá.
