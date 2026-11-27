# Auditar la estrategia de deployment de todo el clúster (y la política de auto-remediación)

Status: Planned. Base: `forgejo/main` (post-#430/#432/#436). Branch: `feat/deployment-strategy-audit` (a crear).
Origen: pregunta del 2026-11-13 durante el incidente de Forgejo — «¿deberíamos revisar la estrategia de todo el clúster?» — y el censo de 20 HelmReleases sin `remediation`.
Procedimiento: `.agents/skills/deployment-strategy-review/SKILL.md` (el HOW). Análisis de fondo: `docs/guides/stateful-ha-storage-tradeoffs.md`.

## Specs

- S1: cada workload con volumen persistente tiene una estrategia de deployment **justificada por su modelo de concurrencia**, no por el default del chart.
- S2: la auditoría es **read-only**: produce una tabla de veredictos con evidencia (`path:line` + render), y toda corrección va a su propio cambio, no a un barrido.
- S3: una ventana de indisponibilidad estimada por workload stateful, medida o justificada, queda registrada (es la cifra que se usa para decidir costo).
- S4: existe una política escrita de **alcance de `upgrade.remediation`**: qué clase de workload la lleva y por qué (auto-rollback tapa el síntoma donde un humano debe verlo).
- S5: nada de esto cambia `strategy` de un workload sin la clasificación documentada de S1.

## Tasks

| ID | Tarea | Superficie | Spec | Checks |
| --- | --- | --- | --- | --- |
| T1 | Censo de workloads con volumen persistente + estrategia **efectiva** leída del render (no del values) | read-only sobre `apps/`, `infrastructure/` | S1, S2 | tabla con `path:line` por fila |
| T2 | Clasificar cada uno (stateful-1w / stateless / no concluyente) y emitir veredicto con el árbol del skill | read-only | S1, S2 | veredicto por workload; `no concluyente` justificado |
| T3 | Estimar (o medir una vez) la ventana de `Recreate` por workload stateful: arranque + detach/attach Longhorn | clúster (una medición por clase de volumen) | S3 | número registrado, con el método |
| T4 | Escribir la **política de `upgrade.remediation`** (§S4) y aplicarla a los workloads que la justifican | doc + `apps/**/helm-release.yaml` (un PR por clase) | S4 | doc aprobado; cambios sólo donde la política lo pide |
| T5 | Registrar las deudas encontradas como tareas propias con su lane (no arreglarlas acá) | este doc | S2 | lista de deudas con dueño |

## Hallazgos iniciales (2026-11-13, antes de empezar)

- Forgejo: `Recreate` explícito (`apps/forgejo/base/helm-release.yaml`), justificado por datadir git + colas + PVC RWO. **Correcto.**
- 20 de los ~26 HelmReleases del repo no declaran `remediation` (censo con `rg -q remediation`). El de Forgejo se corrigió en #436; el resto es T4.
- Ningún workload del repo usa RWX para estado que requiera escritor único (a confirmar en T2).
- `ccnp-global-zero-trust-baseline` + CNPs por workload: el egress es default-deny; cualquier re-land que necesite salir del namespace (p. ej. Fase 2b de Forgejo) requiere lane explícito. No es parte de esta auditoría, pero condiciona T3.

## Log

- L1 (2026-11-13): el humano pregunta si corresponde preparar una skill y/o un plan ODD para un análisis de estrategia de deployment en todo el clúster, a partir del caso Forgejo. Decisión: las dos cosas, con roles separados — el skill clasifica y emite veredicto (reusable, barato), el lane hace el barrido read-only y deja las correcciones como cambios propios.
