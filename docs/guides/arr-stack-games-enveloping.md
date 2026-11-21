# Arr-stack games — enveloping decision (qué corre en Kubernetes y qué no)

Status: Active (slice `feat/arr-stack-games`, base `forgejo/main@bb5bc2bab`). Spec: `odd/tasks/arr-stack-games.md` T10 (S7).
Foundation: `docs/adr/129-arr-stack-games-leg.md`, `docs/research/videogames-lane.md`, `docs/research/games-hardware-viability.md`.
Invariantes que este documento **hereda sin re-abrir**: `docs/guides/arr-stack-topology.md` (un solo PVC, mount contract, writer único) y `docs/guides/arr-stack-standards.md` L0 + L3c (cinco capas).

Este documento decide **dónde corre el cómputo**. El topology decide **dónde viven los bytes**. Son preguntas distintas y la pata falla si se contestan juntas.

## La regla, en una oración

**El cluster posee el estado y el catálogo; la workstation posee el renderer y el display.**

Test que decide cualquier componente futuro, en dos preguntas:

1. ¿Necesita un **display**, un **dispositivo de audio** o un **camino de input de baja latencia**? → **fuera**.
2. ¿Es **stateless o file-only** y sirve **bytes o metadata por red**? → **dentro**.

Si falla las dos, el componente está mal cortado: partilo (la capa 3 va adentro, la capa 1 afuera) antes de preguntar.

## Tabla de enveloping

| Componente | Capa (L3c) | Decisión | Dónde | Razón técnica |
|---|---|---|---|---|
| **RomM** | 3 · library manager | dentro | `apps/media/romm/` (T5), ns `media` | Web service + DB + OIDC + HTTPRoute. No pide display, audio ni evdev. |
| **`media/games`** | corpus | dentro | PVC `qbittorrent-data`, SC `longhorn-media-retain` | Es el único filesystem (ADR-114). No es una decisión de enveloping: es el invariante. |
| **igir** (verificación/sorting DAT) | 4 · adquisición | dentro | CronJob ns `media`, `media/games` **RW** | Determinista y file-only, pero atado al PVC: **sólo puede** correr donde está montado. |
| **publicador `verified/` → `media/games`** | 4 · adquisición | dentro | CronJob ns `media` (`apps/media/games/base/cronjob-publish.yaml`, T5): `/data` entero RW + `~/roms` RO por hostPath | Es el brazo de publicación del writer único (la etapa DAT verifica): file-only, atado al PVC y sin agregar un segundo escritor, red ni secretos. |
| **Cores** (DuckStation, PCSX2, Dolphin, RPCS3, gopher64) | 1 · core | fuera | host (o cliente), sesión de escritorio | Renderer interactivo: display, audio y evdev, tres cosas que un pod no tiene. |
| **Frontend** (ES-DE / RetroArch UI) | 2 · frontend | fuera | host (o cliente) | Es una **sesión**, no un recurso. Sin estado propio que reconciliar. |
| **Sunshine** | transporte | fuera | host | Necesita `/dev/dri` para encode **y** captura de pantalla de una sesión real. |
| **Moonlight** | transporte | fuera | TV / teléfono / miniPC | Decode only. Es un cliente, no un workload. |

## Dentro: por qué cada uno

**RomM.** Es el caso fácil y conviene decirlo: no hay nada exótico acá. Un servicio HTTP con DB, `/config` en PVC propio, `media/games` RO por `subPath`, CNP molde navidrome, identidad `568:568`, RecurringJob grupo `games`. Misma forma que Navidrome y Komga, que ya corren así (`docs/guides/arr-stack-topology.md` §Mount contract). Lo único que agrega es la consecuencia ya aceptada y escrita: una app web con OIDC entrando a una namespace con PSS `enforce: privileged` (ADR-117), con `drop: [ALL]` explícito en el `securityContext` y el gate CI pre-merge como guardrail.

**`media/games`.** No es un componente que "se decide": ADR-114 prohíbe partir el filesystem, un PVC RWO no se monta cross-namespace, y `longhorn-media-retain` es donde viven los snapshots y la lane S3. Cualquier discusión de enveloping que empiece diciendo "pongo la biblioteca en el host" empieza rompiendo el invariante más caro del repo.

**igir.** Este es el componente que **prueba** que "dentro" no es preferencia. Un gestor basado en DAT es lo más determinista que hay en todo el arr-stack: mismo input, mismo output, sin ratio, sin seeding, sin UI, sin GPU. Por forma es un `CronJob` (`docs/guides/arr-stack-standards.md` L3c). Pero además **no tiene alternativa**: la lane DAT es el writer único de `media/games` (topology §Pata videojuegos), así que el proceso tiene que ver ese filesystem, y ese filesystem sólo existe montado en la namespace `media`. Envolver igir fuera del cluster no es "más simple": es imposible sin copiar la biblioteca y volver a introducir la copia 2× que todo el diseño evita.

Corolario útil: **el criterio no es "¿es cómodo en k8s?" sino "¿dónde está el dato que necesita?"**. Un Job de una sola pasada con un PVC montado no cuesta nada; el costo real de k8s aparece con estado de sesión, y el renderer es puro estado de sesión.

### El handoff de publicación (T5)

El writer único ya tiene forma declarada: `apps/media/games/base/cronjob-publish.yaml` con el script `apps/media/games/base/publish.py`, descrito en `apps/media/games/base/README.md`. No cambia ninguna decisión anterior: la aplica. El orden sigue siendo **bytes → DAT → promote → publish** (`docs/guides/arr-stack-rebuild-from-scratch.md` §2.1): el engine SDRL posee `~/roms/incoming/manifest.jsonl` y `~/roms/verified/<platform>/` en el host, y el CronJob es el único proceso que cruza esa frontera hacia `/data/media/games/<platform>/`.

Tres consecuencias del corte, todas verificables sin cluster:

- **El hostPath es RO y el PVC es entero.** La raíz `~/roms` se monta sin escritura (nunca un `.tmp` del lado del engine); `qbittorrent-data` se monta en `/data` **sin `subPath`**, porque un `subPath` devuelve EXDEV en `link(2)` y degrada cualquier import a copia 2x. RomM queda exactamente como estaba: `subPath: media/games`, `readOnly: true`, export `gamelist.xml`/Pegasus apagados. Un reader que escribe ya no es un riesgo teórico: es un segundo writer y por definición fuera del contrato.
- **La compuerta es el veredicto, no el nombre.** El Job no publica por existir un archivo en `verified/`: exige una entrada `VERIFIED` en el manifiesto, vuelve a medir sha256/tamaño en staging, omite destinos ya idénticos y se niega a sobrescribir bytes distintos. Está suspendido con schedule de 31 de febrero: publicar lo dispara el operador leyendo ese manifiesto, no un reloj.
- **La forma es reutilizable (S6).** El límite es `verify(candidate, verifier_ref) -> verdict`; DAT es la instancia de juegos y el publicador sólo consume el veredicto. La misma frontera writer-único/reader-RO sirve para FLAC en música o para perfiles de calidad en cine sin re-decirla acá.

La adopción del base en el agregador Flux y el primer Job son decisiones de despliegue posteriores; este documento fija el límite, no lo conecta.

## Fuera: por qué cada uno

**Cores.** Un pod no tiene display, no tiene dispositivo de audio y no tiene evdev. Lo que tiene es un filesystem y una red. Pasarle las tres cosas no es configuración, es un transplante:

- **Display.** El render necesita el nodo DRM (`/dev/dri/card0`) y **DRM master es exclusivo**: mientras el compositor del host lo tiene, ningún otro proceso dibuja en ese dispositivo. Un pod que lo reciba por `hostPath` no comparte la pantalla, la **toma** — y para devolverla hay que sacar al host de su sesión. La alternativa sin tomar el device es un display virtual (Xvfb/vkms), que rasteriza por software: con 7 CUs y memoria compartida, eso no es "un poco más lento", es el plan muerto.
- **Audio.** No hay `/dev/snd` ni socket de PipeWire en el pod. Si el audio sale por red, deja de ser audio de juego y pasa a ser un artefacto de stream: remuestreo, buffer agregado, y ningún camino de baja latencia para rhythm ni fighting. Es exactamente la clase de título donde 20 ms importan.
- **Input.** El mando vive en el host (evdev/hidraw). Un pod puede recibir el nodo, pero entonces el pod **es** el dueño del dispositivo: no hay hot-plug, no hay remapeo por engine sin recrear el contenedor, y todo el camino de input atraviesa la capa de I/O del contenedor. El mando es el único periférico de la pata donde la latencia se siente (`docs/research/videogames-lane.md` §6).
- **El iGPU es un dispositivo del nodo, no un recurso del cluster.** No hay device plugin para `amdgpu` en este repo (ni `nvidia.com/gpu` ni `gpu.intel` ni `amd.com/gpu` en `infrastructure/`, `apps/` ni `clusters/`), así que el iGPU no es *schedulable*: no hay forma de pedir "medio iGPU" ni de que dos pods no se pisen. El silicio es uno solo — Vega de 7 CUs (`docs/research/videogames-lane.md:71`), con el carve-out UMA de 2 GB y los 42,7 GB/s del host (`docs/guides/hardware-inventory.md:19`, `:58`) — y ya es el techo de lo que da esta máquina a 720p low (`docs/research/games-hardware-viability.md` §5). Containerizar el renderer no agrega CUs: agrega una capa entre el juego y el device.

Containerizar un renderer interactivo compra **garantías de scheduling que nadie pidió** y cuesta las dos cosas que sí importan: **passthrough de device** e **input latency**.

**Frontend.** ES-DE y la UI de RetroArch son un lanzador con una ventana, un gamepad y un theme. No tienen estado propio que reconciliar, no sirven bytes, y dependen del mismo display/audio/evdev que los cores. Decir "el frontend va en el cluster" es decir "el escritorio va en el cluster", que es la discusión anterior otra vez. Nota de secuencia, no de enveloping: el frontend y los cores se **documentan, no se empaquetan** (T7); no hay artefacto reconciliable que producir.

**Sunshine.** Necesita las dos cosas que el host tiene y el pod no: el device de encode (`/dev/dri/renderD128`) **y** la captura de una sesión gráfica real. Es el encode side, corre donde corre el renderer por definición.

**Moonlight.** Decode y presentación. Corre en la TV, el teléfono o el miniPC. No tiene estado, no escribe nada, no es un workload: es un cliente, igual que Komelia lo es de Komga.

## La trampa del encode (nombrarla antes de comprar hardware)

Este host tiene **exactamente la forma** del bug que rompe el streaming después de agregar una GPU discreta: el issue #1660 de Sunshine es un 5600G **con dGPU** donde `/dev/dri/card0` no existía para la APU y VAAPI hacía coredump al reconectar. En un host APU+dGPU el nodo "card0" deja de ser el que uno asume, y el encoder termina apuntando al silicio equivocado. Antes de construir el lado Sunshine hay que **fijar el dispositivo de encode** (y saber si encodea VCN, NVENC o AMF), no después. El chequeo concreto y el presupuesto de latencia están en `docs/research/games-hardware-viability.md` §4; la misma advertencia figura en `docs/research/gpu-16gb-pilot.md:70`.

Consecuencia de enveloping: mientras el encoder sea el iGPU, **Sunshine comparte silicio con el renderer**, porque están en la misma máquina. Eso no es un problema de orquestación, es un techo físico — y es la razón por la que el streaming no se arregla metiéndolo al cluster.

## El caso opuesto, argumentado en serio

El argumento **no** es "VNC es feo". El argumento real es este: *el homelab ya demuestra que un workload declarativo es más mantenible que una sesión a mano; si el emulador corre como pod, hereda pin de versión por digest, rollback, backup de `/config` en la lane S3, y desaparece el drift de "la versión de PCSX2 que instalé en abril". Con VNC o con un device plugin, accedés desde cualquier navegador y el renderer deja de ser una máquina y pasa a ser un recurso que el scheduler ubica.*

Es un buen argumento, y es falso **en este host**, por cuatro razones que no son de gusto:

1. **No hay device plugin para este iGPU.** Un recurso `amd.com/gpu` requeriría un plugin que no existe en el repo, y sin plugin no hay scheduling: hay `hostPath`. Un pod con `hostPath: /dev/dri` no es un workload reconciliable, es un proxy de la sesión del host con `securityContext` de adorno. Y el PSS de la namespace (`enforce: privileged`, ADR-117) **lo admitiría** — que es precisamente por qué esta decisión se escribe acá y no se delega a un policy engine.
2. **VNC destruye la aceleración.** VNC entrega un framebuffer de CPU: no hay Vulkan. PCSX2, RPCS3 y gopher64 usan Vulkan en su camino rápido, DuckStation necesita OpenGL/Vulkan, y el render por software ya está descartado por el punto del display. Lo que se gana en uniformidad se paga en el único eje que el usuario nota.
3. **El audio se convierte en artefacto de stream.** Con la sesión adentro del pod, el sonido tiene que salir por red; ahí aparecen remuestreo, buffering y jitter que ningún `securityContext` arregla, y el juego deja de tener un camino de audio de baja latencia.
4. **El pod pelea por los mismos 7 CUs.** Render y, si después entra el encode, comparten el mismo bloque de silicio. `amdgpu` en una APU no tiene particionamiento tipo MIG ni QoS: no hay cuota, hay contención. El cluster no arbitra lo que no ve.

**El caso en que la respuesta se invierte:** un nodo dedicado con una GPU passthrough (VFIO) y un streaming stack real — donde el renderer es un **recurso de la máquina** que se puede pedir, cuotear y aislar, y donde Sunshine corre como sesión del sistema que nadie más disputa. Ahí "el renderer va en el cluster" gana, porque deja de ser un transplante de devices y pasa a ser un device plugin honesto. **Ese host no es este homelab**: hay un solo nodo, un solo iGPU, y la ruta a una GPU de 16 GB está fuera de horizonte y con ROI medido en `docs/research/gpu-16gb-pilot.md`. Cuando exista ese nodo, esta decisión se revisa — no antes.

## La consecuencia de UX que nadie espera

**RomM en el cluster es el catálogo y el selector; apretar "play" pasa en el cliente. No hay lanzamiento cross-machine.**

Dos pasos, no uno: elegís en RomM (web, OIDC, desde cualquier dispositivo), abrís el título en ES-DE o en el core suelto de la workstation, y jugás ahí. Es un costo deliberado del corte. Un botón de play en el navegador es exactamente lo que se compra en §El caso opuesto, y se paga con la aceleración.

Consecuencia operativa, y esto sí hay que tenerlo escrito: **el plano de saves cruza el corte**. El emulador escribe save-states y la tarjeta de memoria en el cliente/host; RomM es el destino de sincronización, y entra por su **API** hacia `/config` — nunca hacia `media/games`, que sigue siendo RO para RomM y propiedad exclusiva del gestor DAT. BIOS y firmware siguen el mismo camino (`/config`), por la misma razón: son infraestructura de emulación, no media (`docs/guides/arr-stack-topology.md` §Pata videojuegos).

## Lo que este documento no decide

- **El despliegue de RomM** (base, production, RecurringJob grupo `games`) es T5/T6; acá sólo se lo ubica.
- **Conectar el publicador al agregador ni lanzar su primer Job**: el base T5 ya existe, pero crear `~/roms` en el host legible por 568 y lanzar un Job desde el CronJob suspendido son decisiones de despliegue del operador.
- **El cliente** (cores, ES-DE, mapeo del mando) es T7: se documenta, no se empaqueta.
- **Storage y lifecycle** siguen en `docs/guides/arr-stack-storage-strategy.md` y en L0. Este documento no agrega clases ni PVCs.

## Referencias

- `docs/guides/arr-stack-topology.md` — layout `/data`, mount contract, writer único (SSOT de dónde viven los bytes).
- `docs/guides/arr-stack-standards.md` L0 (invariantes) y L3c (cinco capas, pata juegos).
- `docs/research/videogames-lane.md` — capas 1–3, veredictos por emulador, mando.
- `docs/research/games-hardware-viability.md` §4 — encode VCN, presupuesto de latencia, issue #1660.
- `docs/research/gpu-16gb-pilot.md` — el nodo con GPU que invertiría esta decisión.
- `docs/adr/129-arr-stack-games-leg.md`, ADR-114 (single PVC), ADR-117 (PSS de `media`).
