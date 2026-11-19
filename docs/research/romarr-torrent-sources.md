# ROMarr — Data Sources de Magnet/Torrenting (research funcional, T0)

Status: Research cerrado (docs-only). Specs: S4, S5, S6 del plan ROMarr as-code (SSOT en el worktree `~/workspaces/homelab.docs-romarr-as-code-plan`, espejo Engram #1939/#1940). Sin MATERIAL secreto.

Fuentes consultadas el 2026-11-19 (documentación oficial del upstream, no inferencia): [README](https://github.com/BlizzHacker/romarr/blob/main/README.md), [GETTING-STARTED.md](https://github.com/BlizzHacker/romarr/blob/main/docs/GETTING-STARTED.md), [PLUGINS.md](https://github.com/BlizzHacker/romarr/blob/main/docs/PLUGINS.md), [INSTALL.md](https://github.com/BlizzHacker/romarr/blob/main/docs/INSTALL.md). Convenciones locales: [acquisition-sdrl](../conventions/acquisition-sdrl.md) §5, [videogames-lane](videogames-lane.md) §5, [torrent-provider-criteria](../guides/torrent-provider-criteria.md), [sdrl-ingest-pipeline](../guides/sdrl-ingest-pipeline.md), ADR-129 §2.

**Límite explícito (S4/S5).** Esto documenta el mecanismo genérico. El agente **no elige ni recomienda** ningún tracker ni habilita ninguna fuente concreta para Resident Evil 1. Cada habilitación es una decisión del operador registrada en la política de T4. Un magnet existe como dato; eso no lo convierte en fuente admitida.

## 1. Taxonomía: qué llama ROMarr «source»

La palabra `source` aparece en cuatro capas distintas. Confundirlas es el error que produce tanto una búsqueda sin resultados como una descarga que nadie importa.

| Capa | Forma en ROMarr | Función | Ejemplos documentados |
|---|---|---|---|
| **Search source / indexer** | *Settings → Indexers*; también variables sembradas `PROWLARR_URL` / `PROWLARR_API_KEY` | Produce candidatos de búsqueda, con scores y razones de rechazo | Prowlarr, Torznab, Newznab, torrent RSS, indexer directo |
| **Download client (transporte)** | *Settings → Download Clients* | Materializa los bytes del protocolo que el candidato anuncia | qBittorrent, Transmission, Deluge, rTorrent, aria2, Flood, BitTorrent/µTorrent, MDM; SABnzbd/NZBGet/NNTP embebido; ROM Hub; Direct HTTP; Headless Browser |
| **ROM Hub plugin** | *Hub → Plugins*, con cliente **ROM Hub** apuntando a un staging escribible | Agrega una fuente o una capability; `search` participa de la búsqueda | plugins de catálogos homebrew, archive, mods, guías; storefront connectors |
| **Library backend** | *Settings → Library & Hub* (`folder`, RomM, Gaseous, Retrom, Gameyfin) | Destino/organización de la biblioteca, no fuente de adquisición | `folder` en `/roms`, RomM como catálogo/lector |

Reglas observables de la documentación oficial:

- **El cliente debe coincidir con el protocolo del release.** Agregar qBittorrent no habilita Usenet ni ROM Hub; la página de Download Clients nombra los protocolos descubiertos. Un candidato encontrado sin cliente para su protocolo queda rankeado y luego rechazado.
- **Un plugin no es una fuente de juegos por defecto.** Instalar ROMarr e instalar un plugin son pasos separados; un plugin agrega *source* o *capability*. Sólo los plugins **habilitados** que declaran `search` entran a la búsqueda, y sólo si además existe un cliente ROM Hub configurado. Un plugin *metadata-only* no se convierte en game search.
- **Los resultados no son bytes verificados.** El flujo termina en el download client, sigue por import y sólo después por verificación DAT (igir en ROMarr; nuestro `verify` es del engine, ver §5).
- **Cada upstream puede cambiar, caer o restringir archivos individuales.** La disponibilidad de un plugin en el catálogo pinned no es una garantía sobre el servicio remoto.

## 2. Flujo oficial de alta (search source + transporte + import)

1. **Destino:** *Settings → Libraries*, carpeta `/roms` en el contenedor. La ruta es la que ve ROMarr, no la del host.
2. **Cliente de descarga:** *Settings → Download Clients* (o el Setup Guide), elegir el del protocolo, usar **Test** antes de guardar. Para torrent/magnet: qBittorrent, Transmission, Deluge u otro; para ROM Hub: cliente **ROM Hub** con staging escribible, p. ej. `/downloads/rom-hub`.
3. **Search source:** *Settings → Indexers*; conectar Prowlarr con URL + API key o agregar un indexer soportado directamente. La doc advierte que una instalación de Prowlarr sin fuentes de juegos configuradas no devuelve resultados.
4. **Búsqueda:** *Interactive Search* con título y plataforma; leer scores y razones de rechazo; revisar región, revisión y formato; elegir un resultado; seguirlo en **Queue**.
5. **Import:** el import programado detecta la descarga terminada; **History** muestra el resultado; la verificación DAT clasifica el archivo como `verified`, `bad dump` o `unknown` (sin DAT, `unknown` no significa dañado).
6. **Archivos ya presentes:** *Manual Import* es un flujo de UI sobre `/downloads` (scan → revisar plataforma y DAT → Import → History), **no** un endpoint medido en el sandbox (ver T1).

**Paths que deben coincidir:** la ruta que el cliente reporta debe ser visible dentro de ROMarr carácter por carácter, o resolverse con *remote path mappings*. `localhost` dentro de un contenedor es el propio contenedor: usar nombre de servicio en red compartida o IP/host publicado. Staging propuesto para nuestra integración: `/downloads/rom-hub`, montado también en el bridge SDRL (T3); nunca `media/games`.

## 3. Modelo de credenciales (nombres, nunca valores)

| Credencial | Dónde vive | Regla |
|---|---|---|
| `ROMARR_API_KEY` | entorno al primer arranque / Settings → General | Fija la clave de API; se envía como `X-Api-Key`. Autoriza la API, no una fuente |
| `ROMARR_PASSWORD` | entorno al primer arranque / claims de la UI | Dueño de la sesión interactiva; **no** desbloquea `/api/*` por sí solo |
| Prowlarr API key | *Settings → Indexers* (sembrada por env) | Se usa para consultar indexers; nunca aparece en git ni en logs |
| qBittorrent / SABnzbd / NZBGet | *Settings → Download Clients* | Credenciales de transporte, separadas del descubrimiento |
| Credenciales de plugins | **ROM Hub**, no ROMarr settings ni config del plugin | Store con clave externa (`ROM_HUB_SECRET_KEY`) o keyring; un login de Archive.org **no** abre archivos restringidos por sus dueños |
| FlareSolverr URL | *Settings → General* / `ROM_HUB_FLARESOLVERR_URL` | Corre host-side en el transporte; los subprocesses de plugins nunca reciben la URL ni las cookies. Decisión separada (T4), no default |

Regla de seed vs. persistencia (INSTALL.md): las variables de conexión siembran **sólo el primer arranque**; después manda la UI/el archivo de estado. `ROMARR_API_KEY`, `ROMARR_PASSWORD`, `ROMARR_AUTH` y las de TLS se leen en cada arranque. Para config-as-code (T2) esto significa que el applier debe tratar `/config/romarr.json` como estado autoritativo posterior al seed, con backup y readback — no depositar secretos en el repo. En nuestro cluster, cualquier credencial va por OpenBao/ExternalSecret (S8).

`ROMARR_ALLOW_UNSANDBOXED_PLUGINS=1` ejecuta plugins **sin confinamiento** (no es un allowlist de filesystem): queda **prohibido en producción**. En Linux el default exige filtro secomp operativo (`pyseccomp`); ROMarr sigue corriendo si la ejecución de plugins se rechaza. Código de terceros corre con los permisos del proceso: instalar sólo fuentes confiables, y aun así el sandbox permite lecturas de filesystem ordinarias como el usuario de ROMarr.

## 4. Implicancias para el contrato SDRL y para T4/T5

- **Forma reutilizable:** search source + `resolve → Candidate[]` con razón visible; transporte separado; staging → import → verificación. Es la misma forma que ya describe [acquisition-sdrl](../conventions/acquisition-sdrl.md) §5, donde ROMarr es referencia, nunca dependencia del camino de adquisición.
- **No se delega:** `admit` (clase + `enabled` del operador), `verify` (identidad size+CRC32/DAT del engine), `promote` (atómico, hardlink, `verified/`), `record` y `enrichment`. El writer único de `media/games` sigue siendo el gestor DAT (ADR-129 §2).
- **Catálogo de T4:** debe poder representar `own_media`, `purchase`, `author_license`, `public_domain`, `magnet`, `torrent`, `usenet`, `plugin-id` + `repo@ref`/endpoint, capability y motivo. Clase `magnet`/`torrent` describe el mecanismo, no una autorización.
- **Selector de T5:** debe mostrar la clase Magnet/Torrenting como opción **representable**, con las opciones habilitadas saliendo de T4. Para RE1, el default sigue siendo `own_media` y `purchase` salvo decisión explícita del operador.
- **Política de proveedores:** si el operador habilita un torrent-provider, pasa por los cinco gates de [torrent-provider-criteria](../guides/torrent-provider-criteria.md) (binding, binding vivo, obligación de seed, hueco con nombre, dominios enumerables). El agente presenta el filtro; **no tildea ninguna fila** ni elige dominios.
- **FlareSolverr:** queda como decisión separada de T4; no se habilita como consecuencia de haber instalado un plugin.

## 5. Resident Evil 1: por qué un magnet público no se auto-admite

RE1 (1996, comercial, bajo copyright) es el fixture del ideal point, no un permiso. Que ROMarr pueda buscar un magnet y que ROM Hub tenga un plugin que devuelva un enlace no cambia ninguna de estas cuatro cosas:

1. **Un magnet es una localizador, no una concesión.** Identifica contenido en una red P2P; no dice quién posee el derecho de distribuirlo ni qué copia es legítima. Nuestra capa `admit` registra clase y grantor; un magnet no los produce.
2. **La verificación DAT responde otra pregunta.** Size + CRC32 contra Redump demuestra integridad de bytes frente a un manifiesto; no demuestra autorización. Un archivo perfectamente verificado puede seguir siendo una copia no autorizada.
3. **El default del sistema ya está decidido (S5, decisión 4 del plan):** para RE1 comercial las fuentes habilitadas por defecto son `own_media` (disco propio + lectora/DAT) y `purchase` (storefront). La clase Magnet/Torrenting se muestra en el selector, pero queda deshabilitada hasta que el operador la habilite en T4 con motivo registrado.
4. **El coste operativo es real aunque el enlace sea público:** obligación de seed, rotación de dominios (`toFQDNs` enumerados en CNP), coherencia de IP entre Prowlarr y qBittorrent/gluetun, y exposición de plugins de terceros con permisos del proceso. Nada de eso se decide automáticamente porque un campo `enabled` exista en ROMarr.

Enunciado observable para T5: el usuario elige «Resident Evil 1», ve las clases de fuente —incluida **Magnet/Torrenting**— y ve cuáles están activas según política. La salida del ideal point es **esa selección**, no la existencia de un tracker ni un magnet que el agente haya elegido.

## 6. Huecos que quedan para otras lanes

- T1: medir la superficie **versionada** `/api/v1/...` que declara el upstream; los probes anteriores probaron rutas sin versión (ver `romarr-evaluation.md`).
- T2: qué campos de `/config/romarr.json` son seed-only y cuáles son estado mutado por UI; readback y `--check`.
- T3: staging `/downloads/rom-hub` → `sdrl_dats.py` + `Engine.promote`, sin nuevo writer.
- T4: catálogo firmado por el operador, con `repo@ref` para plugins y seccomp como requisito.
- T5: modelo de datos del selector con la clase Magnet/Torrenting, opciones desde T4, fixture RE1.
