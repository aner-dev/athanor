# ODD: arr-stack-games — el corpus y el reader, ahora sí

Status: Active — slice `feat/arr-stack-games`, base `forgejo/main@bb5bc2bab`. Hereda las decisiones de `odd/tasks/arr-stack-videogames.md` (mergeado #601) y las corrige donde estaban mal.
Scope: desplegar la pata juegos — corrección de documentos, auditoría de requisitos por emulador, corpus verificado, RomM como reader, cliente y mando. **No** incluye GPU dedicada (fuera de horizonte, ver `docs/research/gpu-16gb-pilot.md`).

## Correcciones que este slice debe a los documentos ya mergeados

Dos afirmaciones falsas quedaron en `main` y se corrigen acá, no se heredan:

1. **Ancho de banda**: los docs usan 51,2 GB/s. El host corre a **2667 MT/s** — medido con `dmidecode`, dos módulos — o sea **42,7 GB/s**. Todo cálculo de techo estaba 17 % optimista (`docs/guides/hardware-inventory.md:58` ya lo decía).
2. **Bloodborne**: `docs/research/games-hardware-viability.md:47` presenta la emulación como única ruta. Desde octubre de 2026 existen **port nativo** (`bbport` 0.7) y **recompilación estática** (`bloodborne-recomp` 0.10.1). El doc está viejo.

## Specs

- S1: `¿A cuánto acceso de todos los juegos de última generación y últimas generaciones tengo acceso al porcentaje?` — la respuesta medida es: PS4 **90,3 %** por versión de PC (3.003/3.325 notables), PS3 **57,4 %** (1.045/1.819); el residual sin PC es 9,7 % y 42,6 % respectivamente.
- S2: `no necesito la play 4 y play 3 por lógica de la funcionalidad del emulador. ¿Es esto correcto?` — **correcto**. No se requiere la consola. Lo que falta es **GPU**, no hardware de origen. Esta spec existe para que ningún documento del repo vuelva a afirmar lo contrario.
- S3: `Quiero empezar a planificar el R Stack de video games … empecemos a planificar la gran implementación e integración en el stack que esto conllevaría` — plan + despliegue real de la pata, no más research suelto.
- S4: `es bastante viable torrentear por BPN juegos como Arkham Knight de PS3, The Witcher 3 de Play 4, y Red Deck Redemption y God of War 4 de Play 4 corren en mi actual hardware` — de esos cuatro, los cuatro tienen versión de PC; Arkham Knight es PS4/PC (2015), no PS3. Corren en la Vega 7 a 720p Low.
- S5: la `UI para elegir` (spec S5 de la pata anterior, nunca desplegada) — RomM como catálogo web en el cluster.
- S8: `primero eso que mencionas del save no es un entre comillas respalda los antes de borrar cierro comillas sino una demanda arquitectural y super fuerte en todo el plan yo tengo que estar asegurado que voy a poder guardar la partida cada vez que entre un juego y si no puedo guardar partida o no me debe dejar entrar el juego` — el guardado es requisito de entrada, no recomendación. Clase `irreplaceable` (ADR-128). Bloquea cualquier título largo hasta que exista backup verificado con restore probado.
- S7: `analizar el Kubernetes Enveloping de cada engin ya que quizá no es necesario meterle todo el workload de Kubernetes a esos engines y al video game R stack setup y quizás es mejor correrlos en el host o fuera del Home Lab y Kubernetes o deberíamos integrarlo en Kubernetes.` — decisión de enveloping por componente, y el argumento opuesto considerado en serio.
- S6: `con la IA, el red building de juegos … está sucediendo` — la recompilación estática es real y cambia el mapa de rutas por título; el plan debe contemplarla como tercera vía, no como curiosidad.

## Tasks

- T1 (S1,S2): corrección de los dos documentos mergeados (42,7 GB/s + rutas de Bloodborne) y actualización de la tabla de acceso en `docs/research/games-hardware-viability.md`. Route: inline. Commit propio, es la deuda.
- T2 (S2,S6): `docs/research/emulator-requirements-audit.md` — por emulador: qué archivo exige estrictamente, si es de consola o de vendor, qué reemplazo libre existe, qué se degrada sin él. Es el documento que impide repetir la discusión de esta semana. Route: worker.
- T3 (S4): `docs/guides/arr-stack-acquisition-classes.md` — las **dos clases de adquisición** que ADR-128 no contempla: (a) título con versión de PC → storefront/Proton, sin emulador; (b) exclusivo de plataforma → set DAT verificado. Árbol de decisión, y enmienda a `arr-stack-standards.md` L3c. Route: worker.
- T10 (S7): `docs/guides/arr-stack-games-enveloping.md` — qué va en Kubernetes y qué no, por componente: RomM y la biblioteca dentro, cores y Sunshine fuera. Con la razón técnica por componente, no preferencia. Enmienda `arr-stack-topology.md`.
- T4 (S4): medir el corpus real. **Hecho** — 12 DAT sumados, sin descargar una ROM. Total **49,5 TiB**; sólo PSA/GB/GBC/GBA/N64/Mega Drive caben en 271 GiB (62,7 GiB). NDS solo = 401 GiB. PS2 = 25,5 TiB, Wii = 16,3 TiB. Route: worker.
- T5 (S5): `apps/media/romm/base/` — **DIFERIDO por decisión del humano (2026-11-17).** RomM no tiene sqlite: exige MariaDB o PostgreSQL y `DB_HOST` obligatorio, así que `/config` no puede hospedar la base. La ruta de DB queda como decisión abierta (CNPG vs MariaDB en pod). Route: worker, bloqueado.
- T6 (S5): `apps/media/romm/production/` + layer-05 + RecurringJob grupo `games`. **Diferido con T5.** Route: worker.
- T7 (S5): cliente — `docs/guides/arr-stack-games-client.md`. **Hecho:** 109 líneas, tabla por plataforma, ES-DE, decisión de mando, streaming opcional. Gap declarado: el audit no tiene filas para NES/SNES/GB/GBC/GBA. Route: worker.
- T11 (S8): arquitectura de guardado, **bloqueante antes del primer título largo**. Piezas: (a) separar guardado del directorio de instalación por diseño; (b) sincronizador con inventario por título (candidato: Ludusavi para PC/Proton, guardados de RomM por WebDAV para emuladores); (c) destino en la lane `athanor-vault`, nunca `athanor-media`; (d) compuerta: sin backup verificado y restore probado, no se libera espacio. Documentado en `docs/guides/arr-stack-games-client.md` §5bis; falta el procedimiento ejecutable y la prueba de restore. Route: worker, tras decidir la DB de RomM.
- T8 (S3): validación pre-merge del slice (`validate-kustomize`, `validate-kubeconform`, `check-adr`, `check-base-integrity`, par `testing:*` declarado). Route: inline.
- T9 (S3): PR con el plan completo y el primer workload real de la pata. Route: inline.

## Fuera de scope

GPU dedicada y miniPCs (horizonte +2 años; ROI en `docs/research/gpu-16gb-pilot.md`). Switch 1 y 2 (sin emulador viable / sin emulador). ROMs de PS4 por emulación (RPCS3 y shadPS4 no cambian con este slice).

## Log

- L1: usuario 2026-11-17 — síntesis pedida tras cuatro scouts: `Bastante verbosidad y mucho texto para leer. Aún así lo he leído. Lo que te pido es una síntesis.` + `¿A cuánto acceso de todos los juegos de última generación … al porcentaje?` + `no necesito la play 4 y play 3 por lógica de la funcionalidad del emulador. ¿Es esto correcto?` + `Así que empecemos a planificar la gran implementación e integración en el stack … por favor.` + `O sigues insistiendo en que no podré jugar a más del 50% de los juegos de Play 4 torrenteados. Y que sí o sí necesito la Play 4. No entendí bien eso, aclárate.`
- L2: coordinator — la cifra "más del 50%" **no** fue afirmada por el asistente; el residual sin PC para PS4 es 9,7 %. La afirmación errónea que sí se hizo y se retira es "PS3/PS4 requieren la consola": no la requieren. Lo que falta es GPU.
- L3: verificación del host en esta sesión: `dmidecode -t memory` → **2667 MT/s** en los dos módulos (A-XMP deshabilitado). Ancho de banda real 42,7 GB/s, no 51,2.
- L4: T4 medido con DAT reales (worker). **Corrección material a S4:** la hipótesis de 400 GB es 126,7x menor que el corpus de 12 sets (49,5 TiB). El primer muro no es PS3 sino **NDS (401 GiB)**. PS1 completo son 4.693 GiB, así que "PS1 es barato" era falso a nivel de set completo; sólo a nivel de selección curada. Un NAS de 16 TB **no** destraba PS2 (25,5 TiB) ni Wii (16,3 TiB).
- L5: **T5/T6 diferidos por el humano** (`C: diferir RomM y cerrar el resto`). Motivo técnico registrado: RomM ≥4 no soporta sqlite — `backend/config/config_manager.py` sólo acepta `ROMM_DB_DRIVER=mariadb|mysql|postgresql` y sale con exit(3); `DB_HOST` es obligatorio. La DB no puede vivir en `/config`. Verificado además que RomM **sí** corre con `/roms` read-only (`scan.gamelist.export` default False), así que el diseño de writer único se sostiene. Queda además pendiente una entrada en `contracts/contract.yaml` para `ROMM_AUTH_SECRET_KEY` + password de DB.
- L6: provenance de la medición declarada como límite: redump.org rechazó la conexión y DAT-o-MATIC baneó la red; se midió sobre el espejo `auto-datfile-generator` (No-Intro 2026-06/07, Redump 2026-06).
- L7: usuario 2026-11-17 — `no es un entre comillas respalda los antes de borrar cierro comillas sino una demanda arquitectural y super fuerte en todo el plan … si no puedo guardar partida o no me debe dejar entrar el juego`. Elevado a S8 + T11 bloqueante. Hallazgo asociado: en PC/Proton el guardado vive en `compatdata/<appid>`, **fuera** del directorio del juego, así que la rotación sobrevive por accidente pero nada lo garantiza; y el prefix pesa 1-3 GB por título, o sea que rotar sin contarlo llena el disco con restos.
