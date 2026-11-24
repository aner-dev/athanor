# Document management para LIFESPAN: paperless-ngx vs livianos vs toolkit-CLI

Status: research, 2026-11-16. ODD `odd/tasks/economia-harness.md` (T2 + T4, S4–S6, S8).
Alcance: **análisis y piloto report-only**. Este slice no escribe manifiestos, no toca `apps/` ni `infrastructure/`, no crea namespace y no toca el clúster (S8 + T4).
Volumen real: **1 Factura E/mes** (~12–60 PDFs/año con comprobantes y respaldos). El objetivo es LIFESPAN, no el mes que viene (S8).

**Estado 2026-11-17:** la elección de §5 quedó aceptada como **ADR-128** (`docs/adr/128-personal-document-management.md`), con la decisión folder-first intacta. La evidencia de piloto que cierra parte de los gaps de §9 **no vive en esta rama**: viene de `pilot/document-dms` (rama separada, **no mergeada**), se cita como evidencia externa y no se copia acá.

Etiquetas de evidencia: **VERIFIED** = leído en el repo (`path:line`) o medido hoy en este host;
**SCOUT** = reportado por el scout L2 del task file (2026-11-16), sin URL re-verificable desde este slice;
**INFERRED** = consecuencia de la evidencia, sin medición propia; **OPEN** = hay que medirlo antes de decidir.

## 0. Respuesta corta

| Pregunta | Respuesta |
| --- | --- |
| S6 ¿Cuál es la elegida? | **Una: toolkit-CLI + carpeta default versionable.** No es un DMS, es el sustrato que ningún DMS puede reemplazar. Ver §5. |
| S4/S5 ¿Desplegamos paperless-ngx ahora? | **No ahora.** No lo descarta el RAM (entra de sobra), lo descarta el cociente entre superficie operativa y 1 documento al mes. Ver §4 (costo con fuentes). |
| ¿Hay alternativa Rust/Go más liviana? | **Verificado después, fuera de este slice**, en la rama `pilot/document-dms` (no mergeada): papiro quedó fuera en G0 (0★, 3 días); nexpaper medido (RAM/OCR PASS, **CPU FAIL literal** vs la gate de 500 m); papra aparece como el perfil más fuerte y es el primero de fase-2 según ADR-128. godocs/autofile siguen OPEN. |
| S8 ¿Qué sobrevive 10 años? | Los **archivos + un índice plano** (PDF con nombre canónico + CSV/JSONL). La app es una vista; si muere, los documentos siguen legibles. Eso es lo que decide el orden. |
| Veredicto deploy | **deploy-ahora: nada nuevo.** `toolkit-CLI` ya opera en este host (VERIFIED). **fase-2: piloto DMS (papiro u otro liviano)**, condicionado a los gates de §6. |
| paperless-ngx-ai | **Add-on, no candidato.** Solo tiene sentido si paperless-ngx se despliega; nunca por sí solo. |

## 1. Requisitos que deciden (no los features)

- **LIFESPAN (S8).** El criterio no es "qué DMS tiene mejor UI", es "qué queda cuando la app deja de mantenerse". Un DMS con base de datos propia ata los documentos a su esquema; una carpeta los deja legibles por `pdftotext` en 2036.
- **Volumen mínimo.** 1 Factura E/mes no ejercita lo que un DMS vende (intake masivo, clasificación automática, full-text sobre miles de docs). Ejercita una sola cosa: **guardar bien y encontrar después**.
- **Máquina única.** Presupuesto del nodo: 8000m CPU / 28Gi RAM, caps 7000m / 24Gi (VERIFIED `docs/guides/capacity-vm-plane.md:13,15`), headroom hoy **6900m / 26Gi** (VERIFIED `docs/guides/capacity-vm-plane.md`, §Steady-state totals). CPU Ryzen 5 5600GT (6c/12t), 32 GB, **sin GPU** — OCR es CPU-only (VERIFIED `docs/conventions/hardware-limits.md`).
- **Backup a RustFS.** Todo lo que se guarde tiene que salir a `s3://athanor-backups/<app>/` dentro de la taxonomía de 4 buckets de ADR-047 (VERIFIED `docs/conventions/rustfs-ops.md:64-66`); precedente de recurring job con S3: `apps/media/base/storage/recurring-jobs.yaml:12-13`.
- **API para agente.** El consumidor real es un agente (skill `economia-contador`), no un navegador. Un DMS sin API con token es un DMS que el agente no puede usar.
- **Cero PII en git.** Nombres de archivo y plantillas en repo con placeholders; el PDF real y sus valores viven fuera (vault/carpeta privada).

## 2. Candidato 0 — toolkit-CLI actual (el que ya está)

Referencia completa y pin exacto: document-cli-toolkit (rama feat/professional-infra, 2026-11-10, no presente en este worktree). **No se duplica acá.**
Provenance de esa referencia: vive en la rama `feat/professional-infra` (commit `6a90c11db`), **no está mergeada a `forgejo/main` ni presente en este worktree**; los binarios igual resuelven en el host porque hay instalaciones globales.

**VERIFIED 2026-11-16** (`command -v` en el host): `pdftotext` y `pdfinfo` en `/usr/bin` (poppler host), `qpdf 12.4.2`, `pandoc 3.13`, `typst 0.15.1`, `mlr 6.22.0` (shims mise), `tesseract` en `/usr/bin`; **`ocrmypdf` MISSING**.

Lo que esto ya cubre sin desplegar nada: leer/extraer texto (`pdftotext -layout`), merge/split/check (`qpdf`), OCR de un PDF escaneado (`tesseract` + `pdftoppm`), generar/convertir el entregable (`pandoc` + `typst`), y tabular el índice de documentos (`mlr --csv`).

Lo que **no** cubre y es la única razón por la que un DMS podría entrar: búsqueda full-text sobre un corpus grande, deduplicación, y una UI de intake desde el teléfono.

- Footprint: el de un comando efímero — 0 m/0 Mi en reposo, pico de un proceso (`tesseract` ~1 core por página). **INFERRED**, no hay pod que medir.
- Backup: `tar`/`rsync`/`rclone` de una carpeta a `s3://athanor-backups/documents/`. Un solo artefacto, sin DB que quede desincronizada. **INFERRED**, sin script escrito todavía.
- Mantenimiento: el de `mise install --locked` (VERIFIED `docs/conventions/tooling-mise.md`); drift de pin lo detecta el lockfile.

## 3. Candidatos DMS

### 3.1 paperless-ngx (el que hay que justificar antes de desplegar)

- **Stack**: Django/Python + **Postgres + Redis** obligatorios; Gotenberg y Tika opcionales para formatos raros; OCR vía `ocrmypdf`/Tesseract. **INFERRED** (consistente con S5 del task file: "paperless-ngx en sí es python-written"). En k8s eso es **3 pods mínimos, 5 con los opcionales**, más PVCs, ESO, recurring jobs.
- **Footprint (fuente + fecha)**: mínimo **2 GB RAM**, cómodo **4 GB**, idle reportado **~800 MB–1.2 GB** — **SCOUT 2026-11-16** (L2 del task file; upstream de paperless documenta el mínimo de 2 GB). No medido en este homelab (**OPEN**).
- **OCR**: completo, es su feature central.
- **API agente**: REST con token, buena. Es el candidato con mejor API de la lista por lejos. **INFERRED** del diseño de la app; sin verificar versión de API (**OPEN**).
- **Backup RustFS**: el punto caro — dos piezas que tienen que ser consistentes (document store + Postgres). `document_exporter` + `pg_dump`, o Barman para la DB. Un export a medias deja el índice apuntando a archivos que no están. **INFERRED**.
- **Mantenimiento**: cadencia de release alta + migraciones de Django + dos stateful services. Bajo, pero es **cadencia, no evento**.
- **paperless-ngx-ai**: capa LLM sobre la API de paperless (clasificación/extracción). **Add-on**: suma un tercer servicio y su propio modelo/credencial; su valor es cero sin paperless-ngx. No es un candidato.

### 3.2 papiro

- **Identidad técnica OPEN.** Llega como nombre del scout (**SCOUT 2026-11-16**, etiquetado "liviano"); este slice no pudo re-verificar repo, licencia, stack ni actividad.
- Es el **candidato a piloto** de fase 2 por una razón estructural, no por ficha: el scout lo ubica en la clase liviana (un binario, sin Postgres/Redis), que es exactamente la clase que puede vivir 10 años en un single-node.
- Todo lo demás (OCR, API, backup, DB propia sí/no) queda como **gate del piloto** (§6 G0/G1), no como supuesto.
- **Estado post-G0 (evidencia externa, rama `pilot/document-dms` no mergeada): RECHAZADO.** MIT, 0 estrellas / 0 forks, repo creado 2026-11-13 — 3 días de vida al evaluarlo. No se midió footprint porque no pasó identidad, y para LIFESPAN un bus factor 1 de tres días no compite. La "clase liviana" sigue siendo la hipótesis correcta; este proyecto no la representa.

### 3.3 nexpaper

- **Identidad técnica OPEN** (**SCOUT 2026-11-16**, clase liviana). Sin ficha verificable en este slice.
- Riesgo específico de la clase "liviano nuevo": proyecto chico ⇒ bus factor 1. Para LIFESPAN eso no lo descalifica (los archivos quedan), pero **sí** lo descalifica como *única* vía si su formato de almacenamiento es opaco. Gate G2 (exit path) es el que decide.
- **Estado post-piloto (evidencia externa, rama `pilot/document-dms` no mergeada): G0 PASS condicional, G1–G4 medidos.** AGPL-3.0, 12 estrellas, imagen activa, API `/api/v1`, import de paperless. Medido en k3d: CPU idle 10–21 m, RAM idle 109–170 MiB, pico cgroup 373–384 MiB, OCR 3 págs 11.3 s y 5 págs 13.5–14.3 s; G2 exit path PASS con reserva (`pdftotext` sobre los PDFs sin el pod; el original escaneado da 0 bytes hasta que se archiva la copia searchable), G3 PASS local (el backup propio de la app **no incluye documentos**: son dos piezas; el destino S3 no era alcanzable en el lane), G4 PASS (upload/search/download con claves `npk_` y scopes aislados).
- **G1 CPU FAIL literal:** picos de 694 m en ráfaga, 901 m de promedio sobre una ventana medida de 6.1 s y 1355 m instantáneo contra la gate de **≤500 m**; con tope duro `cpu=500m` la app entra y cumple el tiempo, pero el mismo documento de 5 págs pasa a 27.8 s con 17 s de throttling. Es el dato que hoy lo deja como **reserva**, no como default (ADR-128).
- Trap de despliegue medido, para el chart futuro: un Service llamado igual que el prefijo de env de la app (`NEXPAPER_PORT`) rompe el arranque vía `enableServiceLinks`; se arregla con `enableServiceLinks: false` + la variable explícita.

### 3.4 godocs

- **Identidad técnica OPEN** (**SCOUT 2026-11-16**, clase liviana). Sin ficha verificable en este slice.
- Se mantiene en la lista de pilotables junto con papiro: mismo criterio, misma gate. Si el piloto se corre, se corre con **un** candidato elegido por ficha (G0), no con dos en paralelo.
- **Estado post-G0 (evidencia externa):** no entró en la tabla G0 del piloto — queda **OPEN**, sin ficha. No se descarta ni se elige.

### 3.5 autofile

- **Identidad técnica OPEN** (**SCOUT 2026-11-16**, clase liviana). Sin ficha verificable en este slice.
- Por el nombre, la hipótesis es **file-organizer** (reglas de nombre/ruta sobre archivos existentes), no DMS con DB. Si se confirma, no compite: se vuelve una capa encima del toolkit-CLI. **OPEN** — no se asume.
- **Estado post-G0 (evidencia externa):** tampoco entró en la tabla G0 del piloto — **OPEN**.

### 3.6 papra (hallazgo posterior, fuera de la lista original)

`papra-hq/papra` no estaba en el scouting de §3.1–3.5: lo levantó el G0 del piloto externo y hoy es **el primero de fase-2 según ADR-128**.

- **G0 (evidencia externa, rama `pilot/document-dms` no mergeada): PASS fuerte.** AGPL-3.0, 5.748 estrellas / 336 forks, activo desde 2025-01, demo viva.
- **Stack:** contenedor único + SQLite embebido, según la guía SelfHost Atlas del 2026-11-16 que cita ADR-128; **no verificado en este slice** ni desplegado en este homelab.
- **Footprint:** 261 MB de idle medido **por esa guía externa**, no acá. Es un dato de tercero, y por eso no decide: lo cierra la gate G1 de §6.
- **Lo que falta para elegirlo:** G1 (footprint propio), G2 (exit path sobre SQLite embebido — el riesgo real de la clase), G3 (backup + restore drill) y G4 (API agente). Todo OPEN.
- **Por qué no se elige ahora igual:** elegir por ficha de terceros es exactamente el error que este doc evita en §5. ADR-128 lo deja como candidato de fase-2, no como default.

## 4. Tabla comparativa

| Criterio | **toolkit-CLI + carpeta** (elegida) | paperless-ngx (+`-ai`) | papra (fase-2, primero) | nexpaper (reserva) | papiro | godocs | autofile |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Stack / deps | poppler host + qpdf/typst/pandoc/mlr vía mise (VERIFIED 2026-11-16); 0 servicios | Python/Django + Postgres + Redis (+Gotenberg/Tika) ⇒ 3–5 pods (INFERRED) | 1 contenedor + SQLite embebido (ADR-128 vía guía externa 2026-11-16; no medido acá) | AGPL-3.0, 12★, API `/api/v1`, import de paperless (G0 externo) | **RECHAZADO en G0** (MIT, 0★, 3 días) | OPEN (SCOUT: liviano) | OPEN (SCOUT: liviano; hipótesis: reglas de archivo) |
| Footprint CPU/RAM | 0 en reposo; ~1 core por página OCR (INFERRED) | mín 2 GB / cómodo 4 GB; idle 0.8–1.2 GB (**SCOUT 2026-11-16**; 2 GB también en docs upstream) → **~8–12 % del headroom de 26 Gi** (INFERRED) | 261 MB idle reportado por la guía externa (no medido acá) — gate G1 | medido en el piloto externo: idle 10–21 m / 109–170 MiB; pico 373–384 MiB; **CPU FAIL literal 694–1355 m vs 500 m** | n/a (fuera en G0) | OPEN — gate G1 | OPEN — gate G1 |
| OCR | `tesseract` + `pdftoppm` presentes, `ocrmypdf` MISSING (VERIFIED 2026-11-16) | completo (ocrmypdf/Tesseract) | OPEN — gate G1 | medido: 3 págs 11.3 s; 5 págs 13.5–14.3 s (27.8 s con tope `cpu=500m`) | — | OPEN | OPEN (improbable) |
| API agente | el shell + shims mise: el agente *es* el cliente | REST + token; `-ai` agrega capa LLM | OPEN — gate G4 | PASS medido: upload 201 / search 200 / download 200 con claves `npk_` de scope aislado | — | OPEN | OPEN |
| Backup RustFS | `tar`/`rsync`/`rclone` de una carpeta a `athanor-backups/documents/`; 1 artefacto, sin DB (INFERRED) | export + `pg_dump`/Barman; 2 piezas a consistir (INFERRED) | OPEN — gate G3 (SQLite + `dokumente/`: 2 piezas) | PASS local: tar de `/data` 5.2 MB/0.33 s, restore en PVC nuevo con checksums idénticos; el backup propio de la app **no trae documentos**; S3 no alcanzable en el lane | — | OPEN — gate G3 | n/a (no tiene estado propio) |
| Mantenimiento | lockfile de mise; drift detectable | cadencia alta + migraciones + 2 stateful | activo desde 2025-01 (5.748★); bus factor por verificar | cadencia media; trap medido: `enableServiceLinks` colisiona con `NEXPAPER_PORT` y crashea el arranque | — | OPEN | OPEN |
| Exit path | ninguno: los archivos **son** el estado | export probado o pérdida | OPEN — gate G2 (SQLite embebido: el riesgo real de esta clase) | PASS con reserva: `pdftotext` sin pod sobre las copias searchable; nombre genérico hasta archivar | — | OPEN — gate G2 | n/a |
| Veredicto | **ELEGIDA (ahora)** | **DESCARTADA ahora**; fase-3 condicional | **PILOTO (fase-2, primero)** — no default | **RESERVA**; G1 CPU FAIL literal | **RECHAZADO G0** | reserva | capa auxiliar si se confirma |

## 5. Elección y rationale (S6, S8)

**Elegida: toolkit-CLI + carpeta default.** Una sola elegida; el resto son candidatos de fase posterior.

Por qué, en orden de peso:

1. **El estado durable son los archivos, no la app.** Un PDF con nombre canónico (`YYYY-MM/YYYY-MM-DD-factura-E-<CUIT>-<n>.pdf`) + un índice plano (`index.csv`: fecha, tipo, contraparte, importe declarado *referenciado*, ruta, hash) se lee con `pdftotext` y `mlr` en cualquier década. Ningún DMS mejora eso, y todo DMS lo pone en riesgo si su esquema cambia.
2. **El costo de paperless-ngx hoy no es RAM, es cociente.** 2–4 GB entran de sobra en 26 Gi de headroom. Lo que no cierra es **5 pods + Postgres + Redis + migraciones de Django para 12 documentos al año**: superficie de falla, de backup y de upgrade permanente a cambio de features (intake masivo, clasificación) que el volumen no ejerce.
3. **El agente ya tiene su interfaz.** El consumidor es una skill; un binario con shims mise es más natural para un agente que un REST con token y una UI web que nadie va a abrir.
4. **Reversibilidad.** Si en dos años el corpus crece (declaraciones, comprobantes de gastos, contratos), migrar carpeta → DMS es `import` en una tarde. Migrar DMS → carpeta es un export que puede perder metadata. Se elige el orden que deja abierta la segunda opción.
5. **LIFESPAN es una propiedad del formato, no del proyecto.** Elegir por estrellas de GitHub es apostar a que el proyecto vive lo que tu burocracia. Elegir por archivos planos es no apostar.

**papiro (u otro liviano) queda como piloto de fase-2, no como elegido**, porque hoy *no hay ficha verificable*: elegir sin stack, sin licencia y sin medir footprint sería exactamente el error que este doc evita.

**Actualización 2026-11-17 (ADR-128, decisión intacta).** El racional de arriba es el que se aceptó; lo que cambió es *quién* es el candidato. La evidencia externa del piloto dejó a **papiro fuera en G0** y subió a **papra** al primer lugar de fase-2, con **nexpaper** como reserva y su G1 CPU en FAIL literal. La carpeta sigue siendo el default: ningún candidato de fase-2 se promueve sin pasar G0–G4 en un slice aparte.

**paperless-ngx-ai** se registra como **add-on**: si algún día entra paperless-ngx, `-ai` es una decisión aparte (suma servicio + credencial de modelo). Nunca se evalúa como alternativa.

## 6. Pilot (T4 — report-only, sin deploy live)

**Regla dura de este slice:** no se toca `apps/` ni `infrastructure/`. Nada de este documento promueve un workload. Una prueba real va en **slice aparte, con autorización explícita**, por la lane `k3d-local-dev` (`.agents/skills/k3d-local-dev/SKILL.md`: cluster efímero, Flux propio sobre la rama del slice, kubeconfig derivado del slug, teardown owned by agent).

### 6.1 Pregunta de evaluación (una sola, falsable)

> ¿Un DMS liviano (papiro u otro) aporta algo que la carpeta + toolkit-CLI no tenga, sobre el intake real de 1 Factura E/mes, a un costo de mantenimiento y footprint **medibles y no mayores**, y con un exit path probado?

Si la respuesta es no en cualquier gate, **no se despliega nada** y la carpeta sigue siendo la respuesta final.

### 6.2 Gates (todos obligatorios; el orden es el del costo)

| Gate | Pregunta | Evidencia que lo cierra |
| --- | --- | --- |
| **G0 identidad** | ¿El candidato existe, con repo, licencia, release <12 meses y stack declarado? | URL + licencia + fecha del último release, listadas en el slice de piloto |
| **G1 footprint** | ¿Steady ≤ **1.5 Gi / ≤ 500m**, con OCR de un PDF de 3–5 páginas en < 60 s en este nodo? | `kubectl top pod` + tiempo de OCR medidos, no estimados |
| **G2 exit path** | ¿Los documentos quedan legibles fuera de la app, con nombre predecible, si la app desaparece? | Copia de la carpeta sin el pod levantado, y `pdftotext` sobre 3 documentos |
| **G3 backup** | ¿Un backup va a `athanor-backups/` y **restaura** a un cluster limpio? | Restore drill ejecutado, con la DB y los archivos consistentes |
| **G4 API agente** | ¿Un agente sube y consulta sin navegador, con token, sin romper el contrato de secretos? | Script de 3 llamadas (upload / search / download) corriendo contra el piloto |

### 6.3 Default no-enforcement

- El piloto **no cambia el camino vigente**: la carpeta default sigue siendo la vía de la Factura E mientras el piloto corre. Ningún script del repo depende del DMS.
- **Ningún gate de CI, branch protection, cron ni alert depende del DMS.** Si el piloto falla, se borra el cluster y no se revierte nada, porque nada se promovió.
- El resultado se registra como **reporte** (sección nueva en el slice de piloto), no como manifiesto. Promover a `apps/` es una decisión posterior, con su propio ODD.
- El piloto no reclama un slot de capacidad permanente: si G1 pasa, la decisión de reservarlo es parte del slice de promoción.

### 6.4 Cero PII

- Documentos de prueba **sintéticos**: facturas ficticias con `<CUIT>`, `<razón social>`, importes de juguete. **Nunca** el PDF real de ARCA, nunca un comprobante real, nunca un CUIT real.
- El piloto no commitea datos: los fixtures viven en el cluster efímero y mueren con él; en el repo solo queda la receta.
- Los montos y valores reales del caso viven fuera de git (vault privado), regla ya fijada por el task file (delegation mandate).

## 7. Qué se hace ahora vs fase-2

| Ahora (este slice y el siguiente) | Fase-2 (slice aparte, con autorización) |
| --- | --- |
| Carpeta default + convención de nombre + `index.csv` mantenido por `mlr` | Piloto DMS en `k3d-local-dev` con G0–G4 |
| OCR puntual con `tesseract` cuando el PDF venga escaneado | Medición G1 en el nodo real |
| `tar`/`rclone` de la carpeta a `s3://athanor-backups/documents/` | Restore drill G3 |
| Nada nuevo que desplegar | Promoción a `apps/` **solo** si G0–G4 pasan y el cociente mejora |

## 8. Fuentes y fechas

- **Repo, VERIFIED 2026-11-16**: `docs/guides/capacity-vm-plane.md:13,15` (budget 8000m/28Gi, caps 7000m/24Gi) y §Steady-state totals (headroom 6900m/26Gi); `docs/conventions/hardware-limits.md` (Ryzen 5 5600GT, 32 GB, sin GPU); `docs/conventions/rustfs-ops.md:64-66` (taxonomía 4 buckets, `s3://athanor-backups/<app>/`); `apps/media/base/storage/recurring-jobs.yaml:12-13` (precedente recurring job con backup S3).
- **Host, VERIFIED 2026-11-16** (`command -v`): poppler (`pdftotext`, `pdfinfo`), `tesseract` en `/usr/bin`; `qpdf 12.4.2`, `pandoc 3.13`, `typst 0.15.1`, `mlr 6.22.0` resueltos por mise; `ocrmypdf` ausente.
- **document-cli-toolkit** (rama feat/professional-infra, 2026-11-10): pin exacto y rationale del toolkit. Provenance: rama `feat/professional-infra`, commit `6a90c11db`, **no mergeada a `forgejo/main`** al escribir esto — se referencia en prosa, no se copia ni se linkea como path.
- **SCOUT 2026-11-16** (L2 de `odd/tasks/economia-harness.md`, scouts de exploración fallidos por rate limit, fallback inline acotado): footprint de paperless-ngx (mín 2 GB, cómodo 4 GB, idle 0.8–1.2 GB) y la clase "liviana" para papiro/nexpaper/godocs/autofile. **Sin URL re-verificable**: es la fuente más débil de este documento y por eso su contenido **no decide** ningún veredicto.
- **Upstream docs de paperless-ngx**: el mínimo de 2 GB RAM también está documentado upstream (coincide con el scout). Re-chequear versión exacta al abrir el piloto.
- **Evidencia externa de piloto (2026-11-16/17): rama `pilot/document-dms`, separada y NO mergeada.** De ahí salen las mediciones citadas en §3.2/§3.3/§3.6, §4 y §9: G0 de papiro/nexpaper/papra, y G1–G4 de nexpaper (idle 10–21 m / 109–170 MiB, pico 373–384 MiB, OCR 11.3/13.5–14.3 s, CPU 694–901–1355 m vs 500 m, tope 500m → 27.8 s y 17 s de throttle, restore drill con checksums idénticos, API con scopes). El reporte ODD de esa rama **no existe en este worktree**, por eso se cita en prosa y no como path.
- **Guía SelfHost Atlas de papra (2026-11-16)**: contenedor único, SQLite embebido, 261 MB de idle medido, 5.748★. Fuente de tercero, citada por ADR-128; no re-verificada en este slice.

## 9. Gaps (OPEN)

1. **Identidad de godocs / autofile**: siguen sin repo, licencia, stack ni actividad verificados — **OPEN**, no entraron en la tabla G0 del piloto.
   - **Resuelto por evidencia externa:** papiro (**RECHAZADO**: MIT, 0★, 3 días) y nexpaper (**G0 PASS condicional**: AGPL-3.0, 12★, `/api/v1`). papra entró como hallazgo nuevo (**G0 PASS fuerte**: AGPL-3.0, 5.748★) y es el primero de fase-2 según ADR-128.
2. **Footprint medido en este nodo**: parcialmente resuelto — nexpaper medido en el piloto externo (RAM/OCR PASS, CPU FAIL literal). papra, godocs y autofile siguen sin medición propia; G1 es lo que lo cierra.
3. **API de paperless-ngx al día**: lo que se afirma acá es de diseño, no de versión. Sigue **OPEN** (irrelevante mientras paperless no se despliega).
4. **Índice de research**: **RESUELTO 2026-11-17** — fila agregada en `docs/research/INDEX.md` para este doc, `factura-e-study-strategy` y `post-job-operations`.
5. **G2 sobre SQLite embebido (papra)**: el exit path de un DMS con DB propia es el riesgo estructural de la clase y no está probado para papra. Lo cierra G2 en el piloto de fase-2; hasta entonces ADR-128 no promueve nada.

## 10. Cierre 2026-11-24 — scouting y estado documental

Sección de síntesis de los tres scouts de `odd/tasks/paperwork-gap-closure.md` (T1, S1–S2). Todo lo que sigue es evidencia de documentación, repositorio o worktrees; **no hay aquí medición propia de gates**. Las etiquetas SCOUT/INFERRED de §0 siguen vigentes.

**Nombre del gap funcional.** Se propone `paperwork-custody` para nombrar el hueco que apunta paperless-ngx: custodia de burocracia personal de bajo volumen y largo horizonte, con nombre canónico, índice plano y texto extraíble sin aplicación siempre encendida. Ya quedó agregado **como `proposed`** en `docs/conventions/ubiquitous-language.md:311-317` (Avoid / Relations / Flagged ambiguities / Status); el sweep de `scripts/check-vocabulary.sh` salió limpio: 0 forbidden-alias hits, 0 NEW, exit 0 (`odd/tasks/paperwork-gap-closure.md:26,34`). No es todavía término canónico: falta confirmación humana.

| Scout | Fuente exacta (URL o `path:line`) | Hallazgo compacto |
| --- | --- | --- |
| Papra, docs oficiales | `https://papra.app/`, `https://docs.papra.app/`, `https://github.com/papra-hq/papra` (repo ya citado en §3.6:89). SCOUT 2026-11-24. | Un contenedor **rootless**; **SQLite** por default; storage en filesystem / S3 / Azure; **OCR Tesseract interno**; ingesta por carpeta `org_<id>` con arquitectura **no-mutadora** (el original no se reescribe); interfaz **REST + CLI + API keys**. **Sin export masivo documentado y sin runbook de backup propio**: son huecos de documentación, no una medición de falla. Confirma la forma de §3.6, no sus gates. |
| Terminología y ubicación local | `docs/adr/128-personal-document-management.md:5` (base `bcc02ff3`: **Proposed**); commit `7c57900a4` (rama `docs/private-document-vault`, **no mergeada**: **Accepted** solo ahí); `docs/adr/144-factura-e-self-service-gate.md:5,10` (**Accepted**, supersede **solo ADR-143**); `docs/conventions/ubiquitous-language.md:311-317`; `docs/research/agentic-contador-harness-reconciliation.md:16`; `odd/tasks/paperwork-gap-closure.md:33-34`. | ADR-128 **no es base aceptada**: el default folder+CLI vive en la rama no mergeada. ADR-144 no cambia ADR-128 ni habilita un DMS. El glosario **no tenía** término de papeleo antes de T5. PKM y sysadmin son complementos/índices de límites, **no SSOT** de custodia. |
| Alternativas, multi-scout | Detalles de stack/actividad: **SCOUT 2026-11-24**. Respaldo local: `docs/research/document-management-alternatives.md:52,56-57,65,72,79,85`; rama no mergeada `feat/personal-finance-infra-ows:docs/research/freelance-bureaucratic-stack.md:154,201,259`. | **paperless-ngx**: broker + Postgres recomendado + migraciones; tiene `document_exporter`, pero el costo sigue siendo la superficie (§5:117). **nexpaper**: un contenedor / SQLite, pero **CPU FAIL literal** en el piloto previo (694–1355 m vs gate 500 m, §3.3:72). **papiro**: 0★ y 3 días de vida (§3.2:65), con export + MCP según el scout. **godocs**: actividad escasa, sin ficha (§3.4:79). **autofile**: necesita Postgres/Redis según el scout (§3.5:85 lo deja OPEN). **Stirling-PDF**: toolbox de PDF, no archivo de custodia (rama `feat/personal-finance-infra-ows`, `:154,201`). |

Esta sección **NO** contiene los veredictos finales de G1–G4 ni la decisión **integrar / no integrar**: los completa el parent después del smoke local (T2–T4 y T6 del task file).

### 10.1 Gates ejecutados — smoke local 2026-11-24

| Gate | Criterio de §6 | Evidencia ejecutada | Veredicto |
| --- | --- | --- | --- |
| **G1 footprint** | steady ≤ 1.5 Gi / ≤ 500 m; OCR de 3–5 páginas en < 60 s | Imagen `ghcr.io/papra-hq/papra:latest` id `00025e52…`, tamaño `961199783` bytes, lista en 7 s. `podman top` RSS sumado = `348332` KiB (**340.2 MiB**); proceso principal `node dist/index.js` = `304628` KiB. `ps` CPU time quedó en `00:00:02` durante 10 s (~0 CPU). PDF de **5 páginas imagen, sin capa de texto**, con token único `ZAFIRO2026`: search pasó de 1 a 2 documentos en **8238 ms**; imagen de 1 página: **2129 ms**. `podman stats` reportó 7 GB por contabilidad del host, por eso se usó RSS de proceso y delta de CPU. | **PASS** |
| **G2 exit path** | documentos legibles fuera de la app, con nombre predecible | Bajo `app-data/documents/org_<id>/originals/doc_<id>.<ext>`: `.txt` de 53 bytes y PNG de 18838 bytes. Descarga por API con SHA256 idéntico al original (`b7acf169…`); `sqlite3 .dump` = 38520 bytes; `documents` = 4 filas. | **PASS con reserva**: la salida son dos artefactos (árbol de archivos + SQLite) con esquema de app; es más débil que el `index.csv` de ADR-128, pero está probada. |
| **G3 backup + restore** | backup consistente que restaura | `cp -a` del `app-data` completo a `/tmp/papra-g3-restored`; contenedor nuevo en `:1222` con el mismo `AUTH_SECRET`, listo en 6 s; search `documentsCount=1`, SHA256 idéntico, 4 filas. | **PASS local**. Queda **OPEN** el destino RustFS/S3 y un runbook propio: upstream no documenta backup/restore dedicado. |
| **G4 API agente** | upload / search / download sin navegador, con token | sign-in 200, creación de API key 200 (`ppapi_…`), organización 200, upload 200, list+search 200, download 200 con hash idéntico. REST + API keys confirmados en docs; CLI `@papra/cli` y SDK documentados; paquete `@papra/webhooks` existe. La CLI **no** se ejecutó en este smoke; MCP no verificado. | **PASS** para el workflow de agente por REST; CLI queda como superficie documentada. |

Detalle de ejecución: los dos primeros intentos fallaron con SQLite `ConnectionFailed(... code 14)` porque la imagen rootless corre como uid 999 y el bind mount era del uid 1000; se corrigió con `--userns keep-id`. Ese fallo fue diagnóstico, no evidencia contra Papra. El PDF de 5 páginas se generó con `typst` + un constructor PNG→PDF sin capa de texto, y se validó con `qpdf --check` (5 páginas, sin errores). Ningún comando tocó el clúster ni `apps/`.

### 10.2 Veredicto final

**NO integrar Papra en el clúster hoy.** Los cuatro gates técnicos están resueltos y pasan, pero el criterio que manda sigue siendo el cociente de ADR-128: ~12 documentos/año, búsqueda no semanal, ingesta desde el celular no habitual y vault no compartido. Ninguno de los tres triggers de fase-2 se cumple, así que un servicio siempre encendido —aunque sea un solo contenedor y 340 MiB— suma superficie de mantenimiento sin ahorro medible. El estado por defecto sigue siendo **`paperwork-custody` implementado como carpeta + CLI pineada**; Papra queda como candidato ya investigado, no como deuda abierta.

Si aparece un trigger (ingesta habitual por teléfono, búsqueda semanal, o vault compartido), la promoción no requiere repetir este research: se abre un slice propio con imagen digest-fijada, `DOCUMENT_STORAGE_DRIVER=s3` contra `athanor-backups/documents/` (ADR-047), copia conjunta de archivos + SQLite + KEK/DEK, y un restore drill contra RustFS antes de exponerlo. Esta sección no promueve nada a `apps/` y no cambia el estado de ADR-128: en `forgejo/main` sigue **Proposed**; el **Accepted** vive solo en la rama no mergeada `docs/private-document-vault`. ADR-144 es **Accepted** y supera únicamente a ADR-143.

### 10.3 Checklist de cierre

- [x] `paperwork-custody` propuesto en el glosario; sweep de vocabulario sin NEW hits.
- [x] G1, G2, G3 y G4 ejecutados con evidencia local; veredicto técnico PASS con las reservas escritas.
- [x] Decisión final: **no integrar ahora**, con triggers explícitos para reabrir.
- [x] Sin manifiestos, sin cluster, sin secretos reales y sin PII en los fixtures.
