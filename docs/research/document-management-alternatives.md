# Document management para LIFESPAN: paperless-ngx vs livianos vs toolkit-CLI

Status: research, 2026-11-16. ODD `odd/tasks/economia-harness.md` (T2 + T4, S4–S6, S8).
Alcance: **análisis y piloto report-only**. Este slice no escribe manifiestos, no toca `apps/` ni `infrastructure/`, no crea namespace y no toca el clúster (S8 + T4).
Volumen real: **1 Factura E/mes** (~12–60 PDFs/año con comprobantes y respaldos). El objetivo es LIFESPAN, no el mes que viene (S8).

Etiquetas de evidencia: **VERIFIED** = leído en el repo (`path:line`) o medido hoy en este host;
**SCOUT** = reportado por el scout L2 del task file (2026-11-16), sin URL re-verificable desde este slice;
**INFERRED** = consecuencia de la evidencia, sin medición propia; **OPEN** = hay que medirlo antes de decidir.

## 0. Respuesta corta

| Pregunta | Respuesta |
| --- | --- |
| S6 ¿Cuál es la elegida? | **Una: toolkit-CLI + carpeta default versionable.** No es un DMS, es el sustrato que ningún DMS puede reemplazar. Ver §5. |
| S4/S5 ¿Desplegamos paperless-ngx ahora? | **No ahora.** No lo descarta el RAM (entra de sobra), lo descarta el cociente entre superficie operativa y 1 documento al mes. Ver §4 (costo con fuentes). |
| ¿Hay alternativa Rust/Go más liviana? | **Hay clase de candidatos livianos, pero sin verificar en este slice.** papiro/nexpaper/godocs/autofile son *nombres del scout*, no fichas técnicas: stack, licencia y actividad están OPEN. |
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

### 3.3 nexpaper

- **Identidad técnica OPEN** (**SCOUT 2026-11-16**, clase liviana). Sin ficha verificable en este slice.
- Riesgo específico de la clase "liviano nuevo": proyecto chico ⇒ bus factor 1. Para LIFESPAN eso no lo descalifica (los archivos quedan), pero **sí** lo descalifica como *única* vía si su formato de almacenamiento es opaco. Gate G2 (exit path) es el que decide.

### 3.4 godocs

- **Identidad técnica OPEN** (**SCOUT 2026-11-16**, clase liviana). Sin ficha verificable en este slice.
- Se mantiene en la lista de pilotables junto con papiro: mismo criterio, misma gate. Si el piloto se corre, se corre con **un** candidato elegido por ficha (G0), no con dos en paralelo.

### 3.5 autofile

- **Identidad técnica OPEN** (**SCOUT 2026-11-16**, clase liviana). Sin ficha verificable en este slice.
- Por el nombre, la hipótesis es **file-organizer** (reglas de nombre/ruta sobre archivos existentes), no DMS con DB. Si se confirma, no compite: se vuelve una capa encima del toolkit-CLI. **OPEN** — no se asume.

## 4. Tabla comparativa

| Criterio | **toolkit-CLI + carpeta** (elegida) | paperless-ngx (+`-ai`) | papiro | nexpaper | godocs | autofile |
| --- | --- | --- | --- | --- | --- | --- |
| Stack / deps | poppler host + qpdf/typst/pandoc/mlr vía mise (VERIFIED 2026-11-16); 0 servicios | Python/Django + Postgres + Redis (+Gotenberg/Tika) ⇒ 3–5 pods (INFERRED) | OPEN (SCOUT: liviano) | OPEN (SCOUT: liviano) | OPEN (SCOUT: liviano) | OPEN (SCOUT: liviano; hipótesis: reglas de archivo) |
| Footprint CPU/RAM | 0 en reposo; ~1 core por página OCR (INFERRED) | mín 2 GB / cómodo 4 GB; idle 0.8–1.2 GB (**SCOUT 2026-11-16**; 2 GB también en docs upstream) → **~8–12 % del headroom de 26 Gi** (INFERRED) | OPEN — gate G1 | OPEN — gate G1 | OPEN — gate G1 | OPEN — gate G1 |
| OCR | `tesseract` + `pdftoppm` presentes, `ocrmypdf` MISSING (VERIFIED 2026-11-16) | completo (ocrmypdf/Tesseract) | OPEN | OPEN | OPEN | OPEN (improbable) |
| API agente | el shell + shims mise: el agente *es* el cliente | REST + token; `-ai` agrega capa LLM | OPEN | OPEN | OPEN | OPEN |
| Backup RustFS | `tar`/`rsync`/`rclone` de una carpeta a `athanor-backups/documents/`; 1 artefacto, sin DB (INFERRED) | export + `pg_dump`/Barman; 2 piezas a consistir (INFERRED) | OPEN — gate G2 | OPEN — gate G2 | OPEN — gate G2 | n/a (no tiene estado propio) |
| Mantenimiento | lockfile de mise; drift detectable | cadencia alta + migraciones + 2 stateful | OPEN | bus factor 1 probable | OPEN | OPEN |
| Exit path | ninguno: los archivos **son** el estado | export probado o pérdida | OPEN — gate G2 | OPEN — gate G2 | OPEN — gate G2 | n/a |
| Veredicto | **ELEGIDA (ahora)** | **DESCARTADA ahora**; fase-3 condicional | **PILOTO (fase-2)** | reserva | reserva | capa auxiliar si se confirma |

## 5. Elección y rationale (S6, S8)

**Elegida: toolkit-CLI + carpeta default.** Una sola elegida; el resto son candidatos de fase posterior.

Por qué, en orden de peso:

1. **El estado durable son los archivos, no la app.** Un PDF con nombre canónico (`YYYY-MM/YYYY-MM-DD-factura-E-<CUIT>-<n>.pdf`) + un índice plano (`index.csv`: fecha, tipo, contraparte, importe declarado *referenciado*, ruta, hash) se lee con `pdftotext` y `mlr` en cualquier década. Ningún DMS mejora eso, y todo DMS lo pone en riesgo si su esquema cambia.
2. **El costo de paperless-ngx hoy no es RAM, es cociente.** 2–4 GB entran de sobra en 26 Gi de headroom. Lo que no cierra es **5 pods + Postgres + Redis + migraciones de Django para 12 documentos al año**: superficie de falla, de backup y de upgrade permanente a cambio de features (intake masivo, clasificación) que el volumen no ejerce.
3. **El agente ya tiene su interfaz.** El consumidor es una skill; un binario con shims mise es más natural para un agente que un REST con token y una UI web que nadie va a abrir.
4. **Reversibilidad.** Si en dos años el corpus crece (declaraciones, comprobantes de gastos, contratos), migrar carpeta → DMS es `import` en una tarde. Migrar DMS → carpeta es un export que puede perder metadata. Se elige el orden que deja abierta la segunda opción.
5. **LIFESPAN es una propiedad del formato, no del proyecto.** Elegir por estrellas de GitHub es apostar a que el proyecto vive lo que tu burocracia. Elegir por archivos planos es no apostar.

**papiro (u otro liviano) queda como piloto de fase-2, no como elegido**, porque hoy *no hay ficha verificable*: elegir sin stack, sin licencia y sin medir footprint sería exactamente el error que este doc evita.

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

## 9. Gaps (OPEN)

1. **Identidad de papiro / nexpaper / godocs / autofile**: sin repo, licencia, stack ni actividad verificados. Bloquea cualquier elección entre ellos; G0 lo cierra en el slice de piloto (requiere red, que este slice no tiene).
2. **Footprint medido de cualquier DMS en este nodo**: no existe. Los números de paperless son del scout + docs upstream. Es exactamente lo que mide G1.
3. **API de paperless-ngx al día**: lo que se afirma acá es de diseño, no de versión.
4. **Índice de research**: `docs/research/INDEX.md` no tiene fila para este documento; esa edición quedó fuera de la superficie asignada a este slice.
