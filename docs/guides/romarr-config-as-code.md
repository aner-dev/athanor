# ROMarr como código — perfil declarativo y applier de `/config/romarr.json`

T2 del plan ROMarr as-code (specs S6 y S8). ROMarr se evalúa como
**referencia viva** del contrato SDRL, no como dependencia del pipeline
(`../conventions/acquisition-sdrl.md` §5): nunca escribe `media/games`, nunca
es segundo writer y RomM sigue siendo el frontend de biblioteca. Este slice
sólo gobierna la configuración declarativa del servicio; no habilita fuentes,
no corre en el cluster y no toca el corpus.

| Pieza | Ruta | Qué posee | Qué nunca hace |
|---|---|---|---|
| Perfil | `../../config/arr-stack/romarr/profile.json` | `version`, `target`, el objeto `managed` y el mapa `secrets` (sólo nombres de env vars) | no contiene credenciales ni valores de entorno; no habilita plugins |
| Applier | `../../scripts/romarr-apply.py` | flatten de `managed` a paths `a.b`, resolución de secretos, merge JSON, backup one-time, escritura atómica, readback y `--check` | no crea el config dir ni el target; no imprime secretos; no instala fuentes ni plugins |
| Tests | `../../tests/scripts/test_romarr_apply.py` | 17 tests offline con un `romarr.json` sintético en un tempdir | no levanta ROMarr, no habla con API, no lee secretos reales |

## 1. Uso

El target se nombra en el perfil y se resuelve **dentro de `--config-dir`**
(default `/config`, el config dir del contenedor):

```sh
python3 scripts/romarr-apply.py --config-dir /config --check   # 0 sin drift · 3 con drift
python3 scripts/romarr-apply.py --config-dir /config           # merge + readback
python3 scripts/romarr-apply.py --config-dir /config --profile config/arr-stack/romarr/profile.json
```

`ROMARR_API_KEY` debe estar presente en el entorno del proceso **en ambos
modos**: `--check` también compara el valor gestionado. El nombre de la
variable está en el perfil; el valor se inyecta desde OpenBao/ExternalSecret,
nunca se escribe en el repo ni se teclea en un comando compartido
(`homelab-secret-management.md`).

| Exit | Significado |
|---|---|
| 0 | aplicado, o `--check` sin drift |
| 2 | uso inválido, perfil/estado inválido o env var ausente/vacía |
| 3 | drift en `--check`, o readback que no coincide (incluye fallo de escritura silencioso) |
| 4 | falta el config dir o el archivo destino (no se crean) |

El applier no elimina claves: `--check` es read-only, no hace backup y no
crea archivos temporales. En apply, el backup `<target>.bak-<UTC>` se crea
**una sola vez**, antes de la primera escritura; applies posteriores (incluso
tras corregir drift) no añaden otro. La escritura usa un temporal en el mismo
directorio + `os.replace`, y el readback relee y compara **todos** los paths
gestionados, no sólo los cambiados.

## 2. Esquema del perfil

```json
{
  "version": 1,
  "target": "romarr.json",
  "managed": {
    "library_path": "/roms",
    "downloads_path": "/downloads",
    "rom_hub": {
      "staging_dir": "/downloads/rom-hub",
      "seccomp_required": true,
      "allow_unsandboxed_plugins": false
    }
  },
  "secrets": { "api_key": "ROMARR_API_KEY" }
}
```

- `version: 1` es obligatoria; otra versión se rechaza con exit 2.
- `target` es un **nombre de archivo** relativo a `--config-dir` (sin `/` ni
  `..`), no una ruta absoluta.
- `managed` se aplana recursivamente: `rom_hub.staging_dir` es la hoja
  `staging_dir` dentro del objeto `rom_hub`. Las hojas son escalares JSON;
  un objeto vacío, un array, un path duplicado o un path que sea prefijo de
  otro se rechazan.
- `secrets` mapea un path destino al **nombre** de una variable de entorno.
  El valor se resuelve en cada ejecución y se trata como otro path gestionado
  (drift, readback y backup incluidos). No puede solaparse con un path de
  `managed`.
- Todo lo que el perfil no nombra se preserva: el merge es por paths, no un
  reemplazo del archivo. El formato JSON se reserializa con `indent=2`, así
  que el diff puede reformatear whitespace sin cambiar valores ajenos.

`library_path` apunta a un directorio propio de ROMarr (`/roms`), nunca a
`media/games`: ADR-129 (`../adr/129-arr-stack-games-leg.md`) nombra al gestor
DAT como escritor único. El staging del cliente ROM Hub queda en
`/downloads/rom-hub`, separado del corpus y listo para el bridge de T3.
`seccomp_required: true` y `allow_unsandboxed_plugins: false` son la
traducción declarativa de la regla de sandboxed plugins (S6): el código de
terceros corre con los permisos del proceso y `ROMARR_ALLOW_UNSANDBOXED_PLUGINS=1`
está prohibido en producción.

## 3. Frontera de secretos y de plugins

- El repo guarda **nombres**, nunca valores. Las credenciales siguen la ruta
  OpenBao → ExternalSecret → entorno del workload; las de plugins viven en
  ROM Hub, no en ROMarr ni en este perfil (S6, S8).
- El applier no imprime valores secretos: drift, readback y `updated` muestran
  `<redacted>` para los paths listados en `secrets`. Los tests usan un valor
  sintético y comprueban que no aparece en el perfil ni en stdout/stderr.
- El backup sí contiene el estado previo del target, incluidos secretos que
  ROMarr haya escrito antes: tratar `romarr.json.bak-*` como material sensible
  y no versionarlo. No hay rotación ni borrado automático de backups.
- Un login de un upstream no abre archivos restringidos por sus dueños, y cada
  upstream puede cambiar, caer o restringir archivos individuales (S6).
- Instalar ROMarr e instalar un plugin son pasos separados: un plugin agrega
  *source* o *capability*; uno *metadata-only* no es game search. Los
  resultados entran por download client → import → verificación DAT. Este
  perfil **no instala ni habilita ningún plugin, indexer ni tracker**; esa
  decisión queda registrada en política y gobernada por S4/S5 del plan.

## 4. Huecos declarados

1. **Seed-only**: según la documentación upstream, las variables de conexión
   siembran valores **sólo en el primer arranque**; después manda la UI/el
   archivo de estado. Este slice trata `/config/romarr.json` como estado
   autoritativo posterior al seed, pero **no ha medido** en un contenedor real
   si ROMarr relee ese JSON en cada arranque ni si todos los paths declarados
   son camelCase/keys válidos del schema real.
2. **API**: la superficie versionada `/api/v1/...` que declara el upstream
   sigue **sin medir**; los probes de T1 cubrieron rutas sin versión
   (`../research/romarr-evaluation.md`). No se afirma import por API.
3. **Sin validación en cluster**: esta lane no arranca ROMarr, no monta
   `/config`, no crea manifiestos Flux ni dispara el applier desde CI. La
   prueba es sintética y offline; no hay prueba de que el archivo escrito
   cambie el comportamiento del servicio.
4. **Sin fuente habilitada**: no se eligió tracker, índice, download client
   ni plugin; ver `../research/romarr-torrent-sources.md` para la taxonomía y
   `torrent-provider-criteria.md` para el filtro de decisión.
5. **Sin bridge**: T3 (staging → `sdrl_dats.py` + `Engine.promote`) es otra
   lane; acá sólo se declara el directorio de staging. La verificación DAT y
   la procedencia siguen siendo autoridad del engine, no de ROMarr.

## 5. Referencias

- [Evaluación en sandbox de ROMarr](../research/romarr-evaluation.md) — hechos medidos y límites de la API.
- [Data sources de magnet/torrenting](../research/romarr-torrent-sources.md) — plugins, clientes, secretos y seccomp.
- [Contrato SDRL](../conventions/acquisition-sdrl.md) §5 — ROMarr como referencia, nunca dependencia.
- [Emuladores como código](emu-config-as-code.md) — el molde INI del que deriva este applier.
- [Gestión de secretos](homelab-secret-management.md) — OpenBao/ExternalSecret como único origen de valores.
