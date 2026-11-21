# Tankarr — piloto semántico de adquisición manga

**Date:** 2026-11-20
**Status:** PILOT COMPLETE — semantic PASS, deployment NOT READY
**Tracker:** [`odd/tasks/tankarr-manga-pilot.md`](../../odd/tasks/tankarr-manga-pilot.md) (T3–T4, S2–S4)
**Testing plan:** [`odd/tankarr-manga-pilot/testing-plan.md`](../../odd/tankarr-manga-pilot/testing-plan.md) §1/§4

Este documento registra la evidencia del piloto semántico de Tankarr contra el caso del operador y los bloqueantes de deployment que quedan abiertos. Es docs-only: no autoriza workload, provider, VPN, secreto ni cluster. ADR-133 (acquisition writers / read-only readers) ya está **Accepted** y no se modifica acá ([`docs/adr/133-acquisition-writers-and-read-only-readers.md`](../adr/133-acquisition-writers-and-read-only-readers.md)); la separación writer/reader por dominio se respeta sin implementar writer alguno.

## 1. Caso del operador

Ejemplos verbatim del caso que motivó el piloto:

- Item deseado: `20th Century Boys`
- Negative control (no debe considerarse el mismo release): `20th & 21st Century Boys Complete v2`

El piloto ejecutó los dos tests upstream que cubren exactamente esas dos caras: el negative control de título y la normalización de forma de serie con el fixture de `last_chapter: 249`.

## 2. Ejecución real (evidencia)

Fuente y scratch, según [`odd/tasks/tankarr-manga-pilot.md`](../../odd/tasks/tankarr-manga-pilot.md) L2 y el testing plan §1/§4:

| Campo | Valor observado |
|---|---|
| Clone | `https://github.com/Renzodef/tankarr.git`, tag `v0.16.0` (commit upstream `ec756ecc`) |
| Scratch | `/tmp/tankarr-pilot.2w1Q8L/src` (fuera del repo) |
| Comando ejecutado (exacto) | `bash run-tests.sh tests/test_release_kind.py::test_title_must_be_a_contiguous_phrase_followed_by_a_marker tests/test_series_form_sync.py::test_book_number_placeholders_are_discarded_without_inventing_chapters` |
| Resultado | `2 passed in 0.12s` |
| Exit code | 0 |
| Log crudo | `/tmp/tankarr-pilot.2w1Q8L/tests.log` (scratch efímero; no versionado) |

El testing plan §4 registra las mismas dos aserciones (W1, W2) como `log-assert` en lane `L2-L3 local`, con `Run state: 2 passed / 0 failed / 0 not-run`. No hubo cluster, qBit, Prowlarr, VPN, tracker ni librería real involucrada.

## 3. Qué prueban los tests — y qué no

| Test | Qué prueba | Alcance real |
|---|---|---|
| `test_title_must_be_a_contiguous_phrase_followed_by_a_marker` | El negative control `20th & 21st Century Boys Complete v2` **no** se acepta como `20th Century Boys`: la frase contiguous y el marcador importan, no la coincidencia de palabras sueltas. | Semántica de título en el fixture upstream. |
| `test_book_number_placeholders_are_discarded_without_inventing_chapters` | La forma de serie del fixture de `20th Century Boys` con `last_chapter: 249` descarta placeholders de número de libro **sin fabricar rangos de capítulos** (la trampa de 249 filas scanlation). | Semántica de normalización de serie en el fixture upstream. |

**No sobreclaim:** nada de esto es evidencia de un release real de provider, de una edición concreta del operador, de salida CBZ ni de `ComicInfo.xml`. Tampoco prueba OCR, categorías de Prowlarr (7020/7030), hardlinks, ni el mount contract `/data` del repo. El veredicto del testing plan es `unverifiable` / `INCOMPLETE` para deployment: el PASS es **sólo semántico**.

## 4. Bloqueantes de deployment

Todos son de implementación, no del veredicto semántico. Ninguno se resuelve en este slice.

| Bloqueante | Evidencia | Owner |
|---|---|---|
| Chart | Existe chart first-party en `contrib/helm/tankarr` (Chart `0.1.0` / appVersion `0.16.0`), pero **no hay artefacto OCI publicado verificado**. ADR-113 exige evaluar la vía de chart nativo antes de asumir un empaquetado alternativo. | Plataforma — próximo slice de packaging |
| Imagen / digest | Imagen declarada `ghcr.io/renzodef/tankarr:0.16.0`; **sin patrón de digest de chart** ni artefacto OCI verificable para pinnear. | Plataforma — próximo slice de packaging |
| Identidad | El chart default es UID/GID `1000`/`1000`; el contrato del repo es `568` (directorio sembrado `568:568` por ops). Sin mapeo validado no hay mount contract. | Plataforma + ops — próximo slice |
| Storage | PVCs default: `10Gi` en `/config` y `200Gi` en `/library`. Sin dimensionamiento propio ni medición de uso real. | Operador (sizing) + plataforma (manifiesto) |
| Auth / secreto | Defaults: `TANKARR_AUTH_REQUIRED=true`, credencial admin generada, **ningún secreto configurado en este repo**. Falta decidir el vehículo (SOPS + Teller / ESO) sin imprimir ni persistir valores. | Operador (gate) + plataforma (vehículo) |
| Provider / download client | Configuración de Prowlarr y qBit **deliberadamente deshabilitada y sin setear** en este piloto; no hay integración runtime probada. | Operador (gate humano) |
| VPN / egress | Sin compra, egress ni ruta VPN decidida; queda como gate humano previo a cualquier tráfico de provider. | Operador (gate humano) |

Referencia de fondo: [`docs/adr/113-chart-vehicle-default.md`](../adr/113-chart-vehicle-default.md) y [`docs/conventions/ubiquitous-language.md`](../conventions/ubiquitous-language.md) (contrato de `568:568`).

## 5. Veredicto y próximo slice

**Semantic match: PASS. No desplegar Tankarr todavía — deployment NOT READY.**

El próximo slice debe resolver, en este orden y antes de cualquier `HelmRelease` o `NetworkPolicy`:

1. Publicación/mirroring del chart OCI y pinneo por digest (o decisión documentada de chart nativo bajo ADR-113).
2. Mapeo UID/GID `1000` → `568` compatible con el mount contract.
3. Dimensionamiento de los PVC (`/config`, `/library`) contra el uso real previsto.
4. Auth y vehículo de secreto para la credencial admin, sin valores en el repo.

Recién después de esos cuatro puntos y de los gates humanos de provider/VPN se puede plantear el cableado operativo. **Librarr sigue siendo el fallback operativo**, pero **no fue re-pilotado** en este slice: su inclusión acá es de estado, no de evidencia nueva.

## 6. Non-goals de este slice

- Sin tilde de provider: ningún tracker ni categoría habilitada.
- Sin compra ni configuración de VPN.
- Sin deployment de workload (ni `HelmRelease`, ni CNP, ni PVC, ni Service).
- Sin escritura en la librería ni salida CBZ/ComicInfo.
- Sin cambio de ADR: ADR-133 ya está Accepted y no se reabre acá.

Índice: [`docs/research/INDEX.md`](INDEX.md).
