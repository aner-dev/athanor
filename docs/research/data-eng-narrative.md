# T7 — Narrativa data-eng (framing para About/CV/LinkedIn)

**Date:** 2026-10-31. **Status:** done (perfil `aner-dev` verificado vía API).
**ODD:** `odd/tasks/professional-infra.md` T7 (S5). **Consume:** T8 (About),
LinkedIn experiencia, CV futuro.

## Verificado (hechos, `gh api` 2026-10-31)

- Cuenta `aner-dev` creada **2025-07-31**, 7 repos públicos.
- `stocks-analytics-elt-pipeline` (Python, último push **2026-01-05**):
  ELT de stocks, proyecto **Completed**.
- `aws-silicon-intel-lakehouse` (Python, último push **2026-01-21**):
  "Market Intelligence Lakehouse on AWS. Medallion Architecture (ELT), Spark,
  Apache Iceberg, AI-semiconductor news tracking" — **Pausado, pivot a plataforma**.
- Después: `athanor` homelab k8s (activo, updated 2026-10-29), dotfiles, tooling.

## Línea de tiempo sin huecos (6 meses data → plataforma)

1. **2025-07 → 2026-01 — Data engineering (~6 meses):** 2 proyectos, Python/ELT.
   Uno terminado y funcional (stocks), uno a arquitectura medallion con
   Spark/Iceberg pausado a mitad (silicon-lakehouse).
2. **2026-01 → hoy — DevOps/k8s:** homelab single-node operado de verdad
   (cluster, pipeline, SLOs, postmortems). Sin solape inventado ni meses vacíos.

## Framing (cómo contarlo, honesto)

- **No esconder data-eng, no venderlo como identidad:** "empecé en data
  engineering (ELT/Python, un pipeline completo + un lakehouse medallion con
  Spark/Iceberg), y pivoté a plataforma porque lo que me interesa es operar
  sistemas, no modelar datos". El pipeline terminado prueba follow-through; el
  pausado prueba que sabe parar un proyecto (decisión, no abandono silencioso).
- **Puente DevOps explícito:** lo reutilizable del pasado — containers,
  Airflow como scheduling/orquestación, IaC para el lakehouse, observabilidad
  de pipelines — es exactamente el vocabulario SRE. Nombrarlo así en
  experiencia, no como "data".
- **Links:** ambos repos linkeados desde About/proyectos con estado visible
  (Completed vs Paused-pivoted-to-platform). Nada de "2 proyectos data" sin
  estado: el estado ES la honestidad.
- **Crítica sincera (S10, registrada):** el homelab como portfolio es evidencia
  inusualmente fuerte para 0-exp (muestra sistemas reales operados, no
  tutoriales), pero NO es experiencia laboral y no debe presentarse como tal.
  Su fuerza multiplica con el primer fixed, no lo reemplaza.

## Checks T7

- [x] Perfil fetcheado (API, no scraping): repos, fechas, descripciones.
- [x] Narrativa con estados + timeline continua (sin hueco 6 meses).
- [x] Framing DevOps (containers/Airflow/IaC/observabilidad) + links.
