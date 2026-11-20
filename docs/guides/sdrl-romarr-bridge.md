# ROMarr staging bridge — del directorio de staging a `verified/`

Status: Active (`feat/sdrl-romarr-bridge`, base `forgejo/main@6989aa926`). Spec: `odd/tasks/sdrl-romarr-bridge.md` T3, S7 y S8.
Contrato: [acquisition-sdrl](../conventions/acquisition-sdrl.md) · topología: [sdrl-ingest-pipeline](sdrl-ingest-pipeline.md) · medición: [ROMarr evaluation](../research/romarr-evaluation.md) · frontera: [ADR-129](../adr/129-arr-stack-games-leg.md) §2.

Este documento describe **cómo se opera** [`scripts/sdrl_romarr_bridge.py`](../../scripts/sdrl_romarr_bridge.py). No provee ROMs, no descarga nada y no habilita fuentes: sólo lee archivos que ROMarr (o el operador) ya dejó en staging.

## 1. Qué es, en una línea

**`RomarrStagingDriver(SourceDriver)` convierte archivos ya staged en un directorio local en `Candidate[]`, los lleva al staging del `Engine` con `link(2)` (o copia), y usa `sdrl_dats.verify_file` como único veredicto de identidad. Sólo los artefactos `VERIFIED` siguen a `Engine.promote` y a `verified/<platform>/`.**

No es un cliente de API y no es un `SourceDriver` drop-in de ROMarr: la conclusión medida en T1 fue **config-as-code + library-directory bridge** ([research §5](../research/romarr-evaluation.md#5-estado-y-huecos-declarados)). El bridge toca el directorio de staging de ROMarr porque es una frontera de archivos observable; no llama a ROMarr, no consulta su DB y no depende de que el servicio esté corriendo.

Lo que **no** hace:

| No hace | Por qué |
|---|---|
| no llama a un endpoint de import | Manual Import es flujo de UI; no hay endpoint de import medido (S7) |
| no descarga ROMs, BIOS ni claves | el bridge lee archivos que ya están en disco; firmware/keys quedan fuera del corpus (S8) |
| no escribe en `media/games` | ADR-129 §2: el único writer de la biblioteca es el gestor DAT |
| no inventa procedencia ni la usa como compuerta | `rom-acquire.py add` y `promote` registran por el mecanismo normal del engine |

## 2. Forma de invocación

```bash
python3 scripts/sdrl_romarr_bridge.py \
    --staging-dir /downloads/rom-hub \
    --dat /ruta/que/el/operador/aporta.dat \
    --platform psx \
    --library /ruta/al/corpus \
    --registry config/arr-stack/sdrl/sources.json
```

| Flag | Default | Significado |
|---|---|---|
| `--staging-dir` | `/downloads/rom-hub` (o `SDRL_ROMARR_STAGING_DIR`) | directorio que se enumera; `resolve()` no mueve bytes |
| `--dat` | requerido (o `SDRL_ROMARR_DAT`) | DAT XML que consume `scripts/sdrl_dats.py` |
| `--platform` | requerido | slug del reader (`psx`, `ps2`, `n64`, `gc`, `ps3`…), usado en `verified/<platform>/` |
| `--library` | `SDRL_ROMS_ROOT` o `~/roms` | raíz del corpus; el bridge escribe `incoming/`, `verified/` y `enrichment/` debajo de ella |
| `--registry` | `config/arr-stack/sdrl/sources.json` | registry SDRL; si declara `romarr-staging`, aporta `source_type`/`grantor` por `Engine.resolve` |

El registry es **opcional para este bridge**: el registry actual no declara `romarr-staging`, así que los candidatos se registran con `source_type=manual` y `grantor=""` por el motor existente. Si se declara una entrada `romarr-staging` con `enabled: true`, el engine normaliza la procedencia desde esa entrada, igual que con cualquier otro adaptador; con `enabled: false` el bridge sale con exit 7 antes de tocar un solo byte. La ausencia de procedencia nunca decide la admisión: lo que admite es la configuración.

Cada archivo del staging se procesa en orden de nombre. Un lote puede tener resultados mixtos: los verificados se promueven, los que fallan el DAT quedan en `incoming/` (cuarentena) y no generan entrada en el inbox.

### Códigos de salida

Mismo dialecto que [`scripts/sdrl.py`](../../scripts/sdrl.py), documentado también en el `--help` del bridge:

| Exit | Significado | Cómo se produce acá |
|---|---|---|
| 0 | ok | todos los archivos del staging pasaron el DAT y se promovieron |
| 2 | uso inválido | falta `--dat`/`--platform`, o `--library` cae bajo `media/games` |
| 3 | archivo o adaptador ausente | staging inexistente, DAT ilegible o staging vacío |
| 7 | fuente deshabilitada | entrada `romarr-staging` con `enabled: false` en el registry |
| 8 | manifiesto inconsistente | `rom-acquire add` no registró el archivo o el hash cambió al promover |
| 9 | no promovible | un archivo no coincidió con el DAT: se imprime `RECHAZADO`, sin artefacto promovido ni línea de inbox para él |

## 3. Identidad: el DAT, y sólo el DAT

El veredicto sale de `sdrl_dats.verify_file`, sin reimplementación:

- la entrada del DAT se busca por **nombre de archivo exacto**;
- se comparan **tamaño exacto + CRC32** siempre;
- se comparan **MD5 y SHA1 sólo si el DAT los declara**;
- sin entrada en el DAT, o con cualquier mismatch, el resultado es `UNVERIFIED`.

| Resultado del DAT | Veredicto | Destino |
|---|---|---|
| coincide size + CRC32 (+ MD5/SHA1 declarados) | `VERIFIED` | `Engine.acquire` → `Engine.promote` → `verified/<platform>/` + `inbox.jsonl` |
| difiere size, CRC32, MD5 o SHA1 declarado | `UNVERIFIED` | queda en `incoming/`; exit 9; sin `verified/`, sin inbox |
| archivo ausente del DAT | `UNVERIFIED` | igual que arriba: el nombre no es identidad |

Un hash prueba identidad, **no autorización**. La procedencia (`source_type`, `grantor`) se registra aparte, tal como la escribe `rom-acquire.py add` en `manifest.jsonl` y `promote` en `enrichment/inbox.jsonl`. El bridge no tiene su propia tabla de clases admitidas.

## 4. Hardlink, nunca move

Dos pasos distintos con reglas distintas, heredadas de [sdrl-ingest-pipeline §4](sdrl-ingest-pipeline.md#4-seeding-hardlink-fijo-y-no-configurable):

1. **staging de ROMarr → staging del engine:** `os.link` primero. Si `link(2)` falla (por ejemplo, el staging y `/tmp` están en filesystems distintos), se degrada a `shutil.copy2`. El archivo original **nunca se borra ni se renombra**; no existe flag, variable ni modo `move`. La prueba es el inode: cuando hay hardlink, original y copia de staging comparten `device + inode`.
2. **`incoming/` → `verified/<platform>/`:** lo hace el engine con `copy2` a `.sdrl-tmp` + `os.replace`, y vuelve a medir el `sha256` antes de escribir el inbox.

`Engine.acquire` borra su directorio temporal al terminar: eso desliga el hardlink intermedio, **no al original**. Por eso la garantía observable es que el staged file sigue ahí, con sus bytes y su inode intactos.

## 5. Frontera de writer único (S8)

`media/games` tiene un solo writer: el gestor DAT ([ADR-129 §2](../adr/129-arr-stack-games-leg.md)). RomM es frontend de biblioteca, consumer de la colección verificada; nunca es writer. SDRL tampoco publica: entrega hasta `verified/<platform>/` y deja el cruce al writer único.

El bridge lo hace ejecutable, no sólo documental:

- rechaza con exit 2 una `--library` bajo `.../media/games/...`;
- rechaza con exit 9 un destino de `fetch()` bajo `.../media/games/...`;
- los tests sintéticos afirman que no aparece ningún archivo bajo `media/games` del repo.

Las otras invariantes de S8 se conservan sin excepción: la identidad es DAT/checksum; la procedencia se registra por el mecanismo normal (PR #697 ya no la exige como compuerta, pero sí la escribe); firmware y claves viven fuera del corpus; secretos se entregan por OpenBao/ExternalSecret y nunca se versionan en git. Nada de esto se negocia en el bridge.

## 6. Lo que S7 midió (y lo que no)

Medición de sandbox de 2026-11-19, resumida; evidencia completa en [ROMarr evaluation](../research/romarr-evaluation.md#3-protocolo-de-evaluaci%C3%B3n-en-sandbox-ejecutado):

| Superficie | Observación medida |
|---|---|
| `/api/health` | público; reporta `library_path:"/roms"`, `romm:true`, `library:true`, `prowlarr:false` |
| `/api/roms` | 200 paginado (`items/total/page/size/pages`) |
| `/api/queue` | 200 con lista vacía |
| `/api/search` | exige URL `http(s)`; con `{"game":...}` devuelve 400 `http(s) URL required` |
| `/api/manual-import`, `/api/plugins`, `/api/settings`, `/api/sources`, `/api/system/status` | 404 en las rutas **sin versión** probadas |
| `openapi.json` | no encontrado en las rutas probadas |
| Auth | `ROMARR_API_KEY` habilita la API con header `X-Api-Key`; `ROMARR_PASSWORD` fija la UI, no habilita la API |

Manual Import es un flujo de UI: copiar un archivo legal a `/downloads`, escanear, revisar plataforma y DAT, importar y verificar en History/destino. **No es un endpoint medido.** Por eso el bridge no intenta automatizarlo: lee el directorio de staging y usa sus propios helpers de DAT.

## 7. Huecos declarados

- **No hay endpoint de API de import**: el flujo de import de ROMarr es de UI y no fue medido como API. Este bridge no lo reemplaza; sólo consume el resultado ya staged.
- **`/api/v1/...` queda sin medir**: los 404 y la ausencia de `openapi.json` son válidos para las rutas sin prefijo de versión probadas. La documentación del upstream describe rutas versionadas que no se probaron.
- **No se usan bytes con copyright en los tests**: los fixtures son bytes sintéticos generados en un tempdir y el DAT se arma con esos mismos digests. Ninguna prueba descarga, ni apunta a un ROM real.
- **Sin validación en cluster vivo**: no hay corrida contra el PVC de arr-stack, RomM, ni el writer DAT real. La prueba es local, offline y sintética; la publicación a `media/games` sigue siendo un acto del writer único.
- El veredicto del DAT cubre identidad de bytes, no bootability, compatibilidad de emulador ni derechos sobre la obra.

## 8. Verificación por efecto

```bash
python3 -m unittest discover -s tests/scripts -v
git diff --check
bash scripts/check-doc-links.sh
```

La suite del bridge (`tests/scripts/test_sdrl_romarr_bridge.py`) cubre: promoción del archivo verificado a `verified/<platform>/`, rechazo sin artefacto promovido del que falla el DAT, supervivencia del original, ausencia de escrituras en `media/games`, procedencia en `manifest.jsonl` + `inbox.jsonl`, hardlink/copy fallback, y los exit 0/2/3/7/9 de la CLI.

## 9. Referencias

- [acquisition-sdrl](../conventions/acquisition-sdrl.md) — contrato de siete sub-funciones; el bridge implementa sólo `resolve`/`fetch`.
- [sdrl-ingest-pipeline](sdrl-ingest-pipeline.md) — topología, procedencia, hardlink y handoff a Enrichment.
- [ROMarr evaluation](../research/romarr-evaluation.md) — medición de S7 y conclusión "library-directory bridge, no SourceDriver drop-in".
- [ADR-129](../adr/129-arr-stack-games-leg.md) — writer único de `media/games`, RomM como consumidor RO.
- [rom-acquisition](rom-acquisition.md) — `source_type`/`grantor` y `manifest.jsonl`, SSOT de procedencia.
