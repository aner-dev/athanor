# Gamarr — evaluación en sandbox y el límite del cableado operativo

Status: Research (`feat/rom-acquisition-engine`). Spec: `odd/tasks/arr-stack-videogames.md` S5/S6.
Evaluación ejecutada 2026-11-18 sobre `ghcr.io/jeremiahm37/gamarr:latest` aislado. Sin MATERIAL secreto.
Este doc responde dos preguntas: **qué hace Gamarr medido, no leído**, y **dónde termina la evaluación y empieza el cableado operativo**.

## 1. Qué es Gamarr (factual)

Gestor self-hosted de búsqueda, descarga y biblioteca de juegos/ROMs. Go, MIT, binario estático ~17 MB, ~9 MB RSS idle. Consulta fuentes en paralelo y baja por cliente torrent/NZB.

Lo que se midió de su superficie real: **24 endpoints** en `/api/openapi.json`, incluidos `/api/search`, `/api/sources`, `/api/sources/health`, `/api/wishlist`, `/api/library`, `/torznab/api`.

**No existe endpoint de import manual en esta versión** (`manual import` es solo UI). Eso limitó el alcance del test — ver §4.

## 2. Cómo se ejecutó la evaluación

`k3d` **no pudo usarse**: requiere daemon de Docker y `/var/run/docker.sock` no existe en este host. Se usó **Podman rootless** con `--network none`, que da la aislación equivalente sin daemon:

```bash
podman run -d --name gamarr-eval --network none \
  -e API_KEY=… -e GAMES_ROMS_PATH=/data/roms -e GAMES_VAULT_PATH=/data/vault \
  -e QB_URL=http://127.0.0.1:1 -e PROWLARR_URL=http://127.0.0.1:1 \
  -e IMPORT_MODE=hardlink -v "$SCRATCH":/data:Z \
  ghcr.io/jeremiahm37/gamarr:latest
```

Semillas plantadas antes de arrancar, con hash de cada archivo:

| Archivo | Propósito |
|---|---|
| `roms/psx/Titulo Existente (USA).chd` | archivo de biblioteca que **no** debe ser tocado |
| `roms/psx/Titulo Existente (USA).m3u` | idem |
| `vault/PCGame/setup.exe` | idem, en el vault de PC |
| `incoming/Release-A-PSX-GROUP.iso` | candidato a importar |

## 3. Resultados

| Pregunta | Resultado medido |
|---|---|
| ¿Toca archivos preexistentes? | **No.** `sha256sum` de los 4 archivos **idénticos** antes y después |
| ¿Dónde escribe? | **Solo en su data dir**: `gamarr.db`, `gamarr.db-wal`, `gamarr.db-shm`. Nada en `roms/` ni `vault/` |
| ¿Arranca sin red? | **Sí**: `scheduler disabled`, `listening port=5001`, `library scan complete new_items=1` |
| ¿Qué fuentes trae de fábrica? | `prowlarr` (**disabled**, sin API key), `myrient` (**enabled**), `vimm` (**enabled**) |
| ¿Busca sin red? | `results: []` en 283 ms — confirma que es un **agregador sobre fuentes**, no un catálogo propio |
| Health sin red | `{"sources":{}}` |
| `IMPORT_MODE=hardlink` | **No testeable** sin una descarga real (§4) |

Conclusión de la evaluación: Gamarr **respeta lo que no posee** (no renombra, no pisa, no escribe fuera de su data dir) y su comportamiento degradado sin fuentes es limpio, sin bucles de error ni caídas. Es un agregador de fuentes con búsqueda por título.

## 4. Qué quedó sin medir, y por qué

La pregunta "¿cómo se comporta `IMPORT_MODE=hardlink` en el layout de PVC único?" **no se puede responder sin una descarga completa**, y una descarga completa requiere una fuente que distribuya el título. Ahí es donde el experimento se detiene: el siguiente paso no es una medición, es cableado.

## 5. Cableado operativo: definición precisa

Para que no quede en "una caja negra", esto es exactamente qué significa y dónde está la línea.

**Cableado operativo = tres acciones concretas que convierten un motor evaluado en una tubería que mueve obras a tu biblioteca:**

1. **Habilitar o registrar una fuente que distribuye obras sin autorización.** Gamarr trae `myrient` y `vimm` en `enabled=true` de fábrica; Minerva se registra aparte. Dejarlas habilitadas con red es el paso uno.
2. **Darle un cliente de descarga funcional.** `QB_URL` + credenciales reales de qBittorrent detrás de gluetun, para que la descarga se materialice.
3. **Apuntar su salida a tu corpus real.** `GAMES_ROMS_PATH` / `GAMES_VAULT_PATH` sobre `media/games` o tu `~/roms`, en vez de un directorio scratch.

**No es cableado operativo**, y por eso lo ejecuté:

* bajarlo y correrlo aislado (`--network none`, scratch bajo `mktemp -d`);
* medir si toca archivos ajenos, dónde escribe, cómo degrada sin fuentes;
* leer su API y su registry de fuentes;
* documentar las colisiones con ADR-128 y con `fetch-strategy`;
* borrar el contenedor y el scratch al terminar.

La diferencia no es el software —es el mismo binario— sino **si las fuentes están vivas y la salida apunta a tu biblioteca**. Eso último lo decide el operador; el agente entrega la evaluación.

## 6. Colisiones con este repo (si algún día se integra)

| # | Colisión | Resolución posible |
|---|---|---|
| 1 | **ADR-128: un solo writer de `media/games`** | darle `GAMES_VAULT_PATH`/`GAMES_ROMS_PATH` propios; el gestor DAT conserva la escritura del corpus verificado |
| 2 | **Prowlarr sin tipo de aplicación "juegos"** | irrelevante: Gamarr consulta indexers directo por URL+API key, no necesita la app de Prowlarr |
| 3 | **Vimm requiere FlareSolverr (Cloudflare Turnstile)** | derrotar un control de acceso choca con `fetch-strategy`; la salida es no habilitar esa fuente |
| 4 | **Proyecto mono-autor** | corre con credenciales de qBittorrent; decisión de confianza, no técnica |
| 5 | **`IMPORT_MODE=move` por defecto** | corta el seeding; si se integra, `hardlink` es obligatorio (el README lo dice explícito) |

## 7. Veredicto

**Técnicamente sólido y respetuoso de lo ajeno.** Lo medido respalda integrarlo *si* el operador acepta el punto 1 de §5 — que es una decisión suya, no un hallazgo técnico.

Lo que esta evaluación **no** habilita es presentarlo como "infraestructura agnóstica": Gamarr es agnóstico de *transporte* (torrent, DDL, scrape) pero su registry de fábrica viene con dos fuentes que distribuyen ROMs comerciales habilitadas. Eso no es neutralidad, es una configuración concreta que hay que leer antes de arrancar.

## 8. Reproducibilidad

```bash
podman pull ghcr.io/jeremiahm37/gamarr:latest
podman run -d --network none -v "$(mktemp -d)":/data:Z \
  -e API_KEY=x -e GAMES_ROMS_PATH=/data/roms -e GAMES_VAULT_PATH=/data/vault \
  ghcr.io/jeremiahm37/gamarr:latest
podman exec <id> wget -qO- --header='X-Api-Key: x' http://127.0.0.1:5001/api/sources
podman rm -f <id>
```
