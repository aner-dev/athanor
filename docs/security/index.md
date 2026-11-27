# Cybersecurity data sources — índice curado

Qué prácticas de seguridad se usan en producción para Kubernetes, por qué cada una existe, y dónde vive cada decisión en athanor. Si venís por un check rojo, empezá por [Quick path](#quick-path); si venís a cablear algo nuevo, la tabla de estándares dice qué toca y qué no.

## Quick path

1. Nuevo en el harness: leé `docs/testing/security-cadence.md` (orden de operaciones + cadencia decidida) y después este índice.
2. Vas a triagear un finding: ubicá su clase abajo (host-kernel → version-check; manifiesto → shift-left; RBAC → prowler on-trigger; imagen → supply-chain).
3. Verificación esperada: cada estándar tiene su fila "cómo lo usa athanor" — si tu cambio contradice una fila, es una decisión, no un detalle: va a ADR o al task doc, no al mensaje del commit.

## Estándares (qué son, por qué importan, qué hace athanor)

| Fuente | Qué es | Por qué se usa en producción | Cómo lo usa athanor |
|--------|--------|------------------------------|---------------------|
| NSA/CISA Kubernetes Hardening Guidance v1.2 | Guía de hardening: escanear pods/imágenes, correr non-root, separar red (control/data plane), auditar logs, defense in depth | Es el baseline que implementan los frameworks de scan (Kubescape NSA-framework, Gatekeeper bundles). El benchmark de Fairwinds muestra que lo que más falla en la práctica es logging y policy enforcement | CNP default-deny, PSS `restricted`, kube-linter SIGNAL cada PR,Expose split público/privado (`website-exposure.md`) |
| CIS Kubernetes Benchmark + K3s hardening guide + self-assessment 1.10 | Checklist prescriptivo por componente (host, API, etcd, kubelet, worker) + guía K3s de qué ya pasa por default y qué requiere intervención | K3s/RKE2 pasan la mayoría por default; lo que exige manos es host-level (sysctl, permisos) y NetworkPolicies/PSS. En single-node los cambios de host = outage, así que van por ceremonia, no por PR | Host PENDING documentado (`cybersecurity-host-operations.md`): kernel `7.1.9-artix1-2`, sysctl y reboot en ventana, nunca desde CI |
| OWASP Kubernetes Top 10 2025 (edición 2025, no 2022) | Ranking de riesgos: K01 workload config → K10 logging/monitoring, con controles ex-2022-K02 dispersos en supply-chain | Ordena el threat-model por riesgo real en vez de por herramienta (prowler-first sería invertido) | Mapeo K01–K10 completo en `security-cadence.md` con gaps declarados: K04 sin engine (decisión), K08/K09 diferidos |
| Supply-chain: SLSA + Sigstore/cosign + digest pins (ADR-015) | Probar qué imagen corre: pin exacto + digest + firma keyless, SBOM/vuln scan de la imagen | Evita tag-mutability y typosquatting de imágenes; `trivy image` sobre runtime mínimo da 0 resultados si la base es mínima | Digest pins sí; `trivy config`/`image` CLEAN probado; cosign diferido (gap-review G1, single-operator threat model) |
| Shift-left: kube-linter / trivy config / kubescape NSA framework | Lintear manifiestos antes de que reconcilien: PSS, probes, SA, imágenes | El paper de evaluación 2025 muestra que misconfig-scan es más CPU-intensivo que vuln-scan: por eso en CI solo lo barato corre siempre | kube-linter SIGNAL cada PR (costo cero); trivy + kubescape admin-run pre-exposición; sin gates cableados |
| Runtime eBPF: Falco / Tetragon | Sensores en kernel: syscalls, file access, egress anómalo en ejecución | Es lo único que ve lo que el estático no puede (comportamiento real). Pero cuesta: DaemonSet + memoria fija + I/O | Phase-4 diferido tras revisit triggers. Sin Tetragon/Falco instalados |
| Prowler (Kubernetes/CIS/NSA checks) | Auditoría pesada: 625 findings típicos, muchos aceptados por diseño (RBAC wildcards, probes cloudflared, checks MANUALes inalcanzables de kubelet) | Es el más completo y el más ruidoso sin baseline; sin allowlist bloquea todo | Receta registrada (`uv tool install --python 3.13`), on-trigger only (workload con RBAC propio o incidente RBAC). Sin pin en `mise` |
| Host-kernel CVE class: version-check | Los image scanners son ciegos a CVEs del kernel del host; el único detector real es comparar `uname -r` contra rangos | Piloto CVE-2026-98432 (`6.19 <= v < 7.2.10`); el nodo corre `7.1.9-artix1-2` = vulnerable, con mitigación sysctl + reboot pendientes | `scripts/check-kernel-range.sh` + `tests/security/kernel-range.yaml` como SIGNAL proxy (mide runner, no nodo; promoción = path de medición del nodo) |

## Lo que producción aprendió a los golpes (single-node)

1. **Baseline-as-code antes que operadores.** Orden: threat-model → baseline → supply-chain → shift-left → admin-run → SLO. Las herramientas sirven al orden, no al revés.
2. **SIGNAL antes que GATE; GATE solo con baseline + trial.** Un checker sin baseline no se cablea como GATE (doctrina del repo). Excepciones como código (`accepted:` con owner + motivo), nunca silencios.
3. **Nada de dos operadores pesados en un nodo.** Trivy-operator ronda 150m/400Mi pero cada scan-job descarga su propia DB (~500MB); kubescape full-stack (operator + kubevuln + storage + node-agent eBPF) se acerca a 2GB. Hay precedente público de un single-node GitOps que con ambos en el primer sync clavó I/O al 100%. Acá: ningún operator instalado, y si algún día entra uno, entra solo, con `CONCURRENT_SCAN_JOBS_LIMIT` bajo y medido contra `hardware-limits.md`.
4. **CI path-gateada + nightly honesty run.** Los jobs caros solo corren si cambió su checker/baseline/wiring; el schedule nocturno evita que los probes se pudran en un árbol quieto. CI nunca toca el clúster (offline por charter).
5. **El split de exposición es absoluto.** Estático público por tunnel+gateway; todo lo demás por tailnet. Sin lane temporal: publicar "provisorio" es como filtran credenciales.

## Dónde vive cada cosa en este repo

| Pregunta | Respuesta |
|----------|-----------|
| Cadencia decidida (qué corre, cuándo, por qué no hay CronJob) | `docs/testing/security-cadence.md` + `docs/conventions/website-exposure.md` §Cadence |
| Qué verifica cada script y qué NO puede probar | `docs/conventions/verifier-registry.md` (cada fila termina en su blind spot) |
| Jobs de CI (forma SIGNAL, path-gates, retry de flakes) | `.forgejo/workflows/pr-gate.yaml` (`lint-signal`, `kernel-range-signal`, …) |
| Host PENDING (kernel, sysctl, orden al levantar) | `docs/research/cybersecurity-host-operations.md` |
| Audit del CVE piloto + schema URL→report | `docs/research/cve-2026-98432-audit.md` (§2, §5, §8; schema §6) |
| Baseline del kernel + checker + fixtures test | `tests/security/kernel-range.yaml`, `scripts/check-kernel-range.sh`, `tests/scripts/test-check-kernel-range.sh` |
| Lane de apps propias (por qué `src/` no lo ve Flux) | `docs/adr/074-monorepo-src-lane.md` |

## Checklist del lector

- [ ] Puedo nombrar los 4 revisit triggers que reabren el debate de operadores/gates.
- [ ] Sé por qué `kernel-range-signal` es SIGNAL y qué lo promocionaría a GATE.
- [ ] Sé por qué `trivy`/`kubescape` están probados pero no cableados, y cuándo corren.
- [ ] Sé por qué `prowler` es on-trigger y dónde está su receta.
- [ ] No propongo un operador nuevo sin números de memoria/CPU/I-O contra `hardware-limits.md`.

## Next step

Slice actual: `odd/tasks/cybersecurity-sources-index.md` (T1 este índice, T2 puntero en `security-cadence.md`). Siguiente propuesto (slice propio, no este): SIGNAL `trivy config` path-gateado sobre `apps/**` con trial previo — nunca directo a GATE.

## Fuentes (curadas)

1. NSA/CISA Kubernetes Hardening Guidance v1.2 (PDF) — <https://media.defense.gov/2022/Aug/29/2003066362/-1/-1/0/CTR_KUBERNETES_HARDENING_GUIDANCE_1.2_20220829.PDF>
2. Anuncio NSA/CISA de la guía — <https://www.nsa.gov/Press-Room/News-Highlights/Article/Article/2716980/nsa-cisa-release-kubernetes-hardening-guidance/>
3. Fairwinds: ¿cumplen los clústeres los checks NSA? — <https://www.fairwinds.com/blog/k8s-benchmark-report-nsa-hardening-checks>
4. K3s CIS Hardening Guide — <https://docs.k3s.io/security/hardening-guide>
5. K3s CIS 1.10 Self-Assessment — <https://docs.k3s.io/security/self-assessment-1.10>
6. RKE2 CIS Hardening Guide — <https://docs.rke2.io/security/hardening_guide>
7. CIS Kubernetes Benchmarks — <https://www.cisecurity.org/benchmark/kubernetes>
8. OWASP Kubernetes Top 10 (edición 2025) — <https://kubernetes-top10.owasp.org/>
9. Evaluación de scanners Kubernetes (paper 2025, CPU misconfig > vuln) — <https://doi.org/10.1145/3721889.3721924>
10. Kubescape vs Trivy Operator, comparativa 2026 — <https://faun.dev/toolbox/kubescape-vs-trivy-operator/>
11. 6 meses con ambos: decisión (trivy ~150m/400Mi, kubescape full-stack ~2GB, node-agent solapa Tetragon) — <https://daylog.frogset.com/271>
12. Precedente single-node: ambos operadores → I/O 100% en el primer sync — <https://www.linkedin.com/posts/prasetiyohadi_kube-gitops-lab-04-trivy-operator-kubescape-activity-7454719622093770752-ev14>
13. Kubescape operator resources (500m/500Mi hasta ~1250 recursos) — <https://kubescape.github.io/helm-charts/>
