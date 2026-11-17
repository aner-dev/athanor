# feat/cybersecurity-sources-index — ODD feature document (Step 0)

Objective: índice curado `docs/security/index.md` (estándares + prácticas prod + por qué) + cableado mínimo al harness existente. Sin operadores, sin gates nuevos, sin tocar el host.

Why: el harness actual (kernel-range SIGNAL, kube-linter SIGNAL, trivy/kubescape admin-run, prowler on-trigger) necesita una referencia única que justifique cada decisión contra estándares — NSA/CISA, CIS, OWASP K8s Top 10 2025 — y contra evidencia de producción single-node.

Scope: `docs/security/index.md` (nuevo), `docs/testing/security-cadence.md` (§ puntero, 3 líneas), este doc. Out of scope: operadores (trivy-operator/kubescape-operator/Tetragon/Falco), gates nuevos, host update/reboot (PENDING), cosign (diferido G1).

Constraints:
- forgejo canonical; no pushes a mirrors; no PRs contra ellos.
- Sin valores secretos; sin acceso al clúster desde CI (`pr-gate.yaml:41`).
- SIGNAL-only; ningún GATE sin baseline (doctrina del repo).
- Commits firmados `git commit -S -s`, sin trailers AI.

Acceptance criteria:
- `docs/security/index.md` existe, con tabla de estándares, prácticas prod + por qué, mapa del repo, checklist de lector, next step y lista de fuentes con URLs.
- `security-cadence.md` apunta al índice desde §Wire.
- `bash scripts/validate-yaml.sh` pasa (si se toca workflow — este slice no lo toca); `git status --short` muestra solo los archivos del scope.

Applicable checks: lectura del índice, `git status --short`. Sin L6, sin clúster.

TDD: no aplica (docs-only). Razón: sin comportamiento ejecutable nuevo; el cableado es un puntero de 3 líneas.

Delivery strategy: direct inline (1 área: docs). ~150 líneas, un work-unit, sin slicing.

Route declaration: direct inline para todas las tareas. Sin scouts (evidencia pre-reunida: web_search NSA/CIS/OWASP + trivy-vs-kubescape + repo ya leído). Sin verifier independiente (sin high-risk item: docs reversibles).

## Specs

- S1 (índice): `docs/security/index.md` con forma cognitive-doc-design (título orientado a outcome, quick path, tabla de decisiones, checklist, next step). Tabla de estándares: NSA/CISA v1.2, CIS Benchmark + K3s hardening/self-assessment 1.10, OWASP K8s Top 10 2025, supply-chain (SLSA/cosign/digest pins), shift-left (trivy/kubescape/kube-linter), runtime eBPF (Falco/Tetragon), prowler, host-kernel version-check. Cada fila: qué es, por qué se usa en prod, cómo lo usa athanor. Sección single-node con números (trivy-operator ~150m/400Mi + scan-jobs con picos; kubescape full-stack ~2GB; ambos juntos en un nodo = I/O 100%).
- S2 (cableado): puntero de 3 líneas en `security-cadence.md` §Wire hacia el índice. Sin cambios en `pr-gate.yaml` en este slice.
- S3 (next, no este slice): SIGNALs propuestos con trial previo — `trivy config` path-gateado sobre `apps/**`, baseline de excepciones `kubescape` NSA — cada uno su propio slice con baseline + trial, nunca directo a GATE.

## Tasks

- [x] T1 (S1) — Escribir `docs/security/index.md` curado.
  - Done 2026-11-17: índice con quick path, tabla de 8 estándares, 5 lecciones single-node, mapa del repo, checklist, next step, 13 fuentes. Forma cognitive-doc-design.
- [x] T2 (S2) — Puntero en `security-cadence.md` + verificación + cierre.
  - Done 2026-11-17, re-aplicado en lane fresco `docs/cybersecurity-guides` (off `forgejo/main`; el lane anterior estaba sobre un `main` stale 165 atrás y se retiró, archivos copiados verbatim). Puntero de 1 línea al índice en §Wire. Sin cambios en `pr-gate.yaml`.
- [x] T3 — `docs/security/human-guide.md`: explicación didáctica end-to-end (arquitectura + funcionamiento), hirer-ready.
  - Done 2026-11-17: 78 líneas, inglés (artefacto hirer-ready), pitch de 30s citable, orden de operaciones con tabla, cadence, 3 red-by-design con close-path, demo de 5 comandos read-only, Q&A dura, checklist. Verificado: estructura + sin placeholders.
- [x] T4 — `docs/security/agentic-guide.md`: briefing funcional para agentes (mapa, comandos exactos, triggers, prohibiciones, orden de explicación).
  - Done 2026-11-17: 71 líneas, inglés, 7 secciones (mapa archivo→rol→comando, comandos exactos, triggers, 7 prohibiciones, orden de lección, estado, regla de cambio). Verificado: estructura + sin placeholders.

## Log

- L1 (2026-11-17, user verbatim): "tira un explore en internet para enriquecer la propuesta buscando informacion relevante. crea un 'index.md' de cybersercurity data sources, quiero tener una reference muy curada y estructurada confiable, estandares cloud cybersecurity e.g.. Quiero entender que practicas se usan en produccion y porque. analiza el repo. Luego de todo eso, si arma el slice y codeá"
