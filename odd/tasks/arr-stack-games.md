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
- S7: `analizar el Kubernetes Enveloping de cada engin ya que quizá no es necesario meterle todo el workload de Kubernetes a esos engines y al video game R stack setup y quizás es mejor correrlos en el host o fuera del Home Lab y Kubernetes o deberíamos integrarlo en Kubernetes.` — decisión de enveloping por componente, y el argumento opuesto considerado en serio.
- S6: `con la IA, el red building de juegos … está sucediendo` — la recompilación estática es real y cambia el mapa de rutas por título; el plan debe contemplarla como tercera vía, no como curiosidad.

## Tasks

- T1 (S1,S2): corrección de los dos documentos mergeados (42,7 GB/s + rutas de Bloodborne) y actualización de la tabla de acceso en `docs/research/games-hardware-viability.md`. Route: inline. Commit propio, es la deuda.
- T2 (S2,S6): `docs/research/emulator-requirements-audit.md` — por emulador: qué archivo exige estrictamente, si es de consola o de vendor, qué reemplazo libre existe, qué se degrada sin él. Es el documento que impide repetir la discusión de esta semana. Route: worker.
- T3 (S4): `docs/guides/arr-stack-acquisition-classes.md` — las **dos clases de adquisición** que ADR-128 no contempla: (a) título con versión de PC → storefront/Proton, sin emulador; (b) exclusivo de plataforma → set DAT verificado. Árbol de decisión, y enmienda a `arr-stack-standards.md` L3c. Route: worker.
- T10 (S7): `docs/guides/arr-stack-games-enveloping.md` — qué va en Kubernetes y qué no, por componente: RomM y la biblioteca dentro, cores y Sunshine fuera. Con la razón técnica por componente, no preferencia. Enmienda `arr-stack-topology.md`.
- T4 (S4): medir el corpus real — bajar los DAT de los sets objetivo, sumar el manifiesto, contrastar con los 271 GB disponibles. Convierte los órdenes de magnitud de `videogames-storage-budget.md` en presupuesto. Route: inline, requiere red y disco.
- T5 (S5): `apps/media/romm/base/` — HelmRelease app-template pinneado, PVC `/config` (`longhorn-strict-local`), mount RO `media/games`, CNP molde navidrome, Service. Route: worker.
- T6 (S5): `apps/media/romm/production/` + entrada layer-05 + RecurringJob grupo `games`. Route: worker.
- T7 (S5): cliente — cores + ES-DE en la workstation, mapeo del mando. Documentar, no empaquetar. Route: inline.
- T8 (S3): validación pre-merge del slice (`validate-kustomize`, `validate-kubeconform`, `check-adr`, `check-base-integrity`, par `testing:*` declarado). Route: inline.
- T9 (S3): PR con el plan completo y el primer workload real de la pata. Route: inline.

## Fuera de scope

GPU dedicada y miniPCs (horizonte +2 años; ROI en `docs/research/gpu-16gb-pilot.md`). Switch 1 y 2 (sin emulador viable / sin emulador). ROMs de PS4 por emulación (RPCS3 y shadPS4 no cambian con este slice).

## Log

- L1: usuario 2026-11-17 — síntesis pedida tras cuatro scouts: `Bastante verbosidad y mucho texto para leer. Aún así lo he leído. Lo que te pido es una síntesis.` + `¿A cuánto acceso de todos los juegos de última generación … al porcentaje?` + `no necesito la play 4 y play 3 por lógica de la funcionalidad del emulador. ¿Es esto correcto?` + `Así que empecemos a planificar la gran implementación e integración en el stack … por favor.` + `O sigues insistiendo en que no podré jugar a más del 50% de los juegos de Play 4 torrenteados. Y que sí o sí necesito la Play 4. No entendí bien eso, aclárate.`
- L2: coordinator — la cifra "más del 50%" **no** fue afirmada por el asistente; el residual sin PC para PS4 es 9,7 %. La afirmación errónea que sí se hizo y se retira es "PS3/PS4 requieren la consola": no la requieren. Lo que falta es GPU.
- L3: verificación del host en esta sesión: `dmidecode -t memory` → **2667 MT/s** en los dos módulos (A-XMP deshabilitado). Ancho de banda real 42,7 GB/s, no 51,2.
