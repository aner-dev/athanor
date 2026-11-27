# ODD: komga-pod-stall — kubelet cuelga con doble volume-entry del mismo PVC

Status: Closed. Date: 2026-11-20 (last Status change). Lane `fix/komga-pod-stall`, base `forgejo/main@5a4120063`. PR #602 (`372b322d5`) mergeado a `forgejo/main`.
Scope: SOLO `apps/media/komga/base/helm-release.yaml` (fusionar `comics`+`manga` en una
entry) + este tracker + postmortem. Sin CNP, sin route, sin otro workload.

## Specs

- S1: `El pod komga (media, PR #587 mergeado) lleva ~1h en ContainerCreating sin IP.`
- S2: `Pod sin podIP y sin CiliumEndpoint 59m (solo eventos Scheduled + SuccessfulAttachVolume).`
- S3: `Seeder throwaway con el MISMO nodo + MISMO PVC qbittorrent-data corrió entero (mkdir/chown 568:568 + ls + exit 0): kubelet, mounts RWO y containerd andan.`
- S4: `Nunca toques otros workloads, nunca apply/edit/exec -it fuera de pods throwaway desechables, nunca leas MATERIAL (SOPS, .sops.yaml, live Secret .data).`
- S5: `Remediación mínima solo si la evidencia la nombra: kubectl delete pod (el RS lo recrea) está pre-autorizado UNA vez más como máximo; si el reemplazo se traba igual, PARÁ y escalá.`
- S6: `Devolver: Causa con evidencia (comando + salida), qué refutó cada hipótesis, estado final del pod (IP/Ready/probes), cambios si los hubo (diff + SHAs), y si escala: qué necesita el humano. Cerrá con Risk: item N (motivo) o Risk: none.`
- S7 (fijación, throwaways A/B/C en nodo vivo): 1 entry + 1 subPath corre en 2.3s; 2 entries del mismo PVC reproducen la firma exacta (`failed to process volumes=[comics]: context deadline exceeded`); 1 entry + 2 subPath-mounts corre sin errores. El fix es UNA sola entry `qbittorrent-data` con los dos mounts.
- S8 (schema): `globalMounts` es array (mold vivo `apps/observability/ntfy/base/helm-release.yaml:174-175`); rama `fix/komga-pod-stall` cumple `branch-worktree-naming.md`.

## Tasks

- T1 (S1-S6): diagnósticos read-only + throwaways A/B/C con scope doas mínimo y revocable. Route: inline (lane dueño: sesión principal).
- T2 (S7): fusionar `comics`+`manga` en una entry `media-library` (mismos paths, mismos subPaths, mismo RO). Route: inline.
- T3: gates `validate-kustomize` + `validate-kubeconform` en verde + `check-base-integrity.sh --base forgejo/main --all`. Route: inline.
- T4: commits `git commit -S -s` (tracker = commit #1, fix = commit #2), push `forgejo`, PR con template + `type:bug`, merge SOLO con token `mergeá`/`apruebo` tras fresh-session review. Route: inline.
- T5: post-reconcile: pod `Running`, IP asignada, probes en verde; actualizar postmortem; revocar scope doas. Route: inline.

## Log

- L1: usuario 2026-11-17 (prompt worker verbatim):
  `# Worker: des-stallear el pod Komga (fix/komga-pod-stall)` + `## Objetivo: El pod komga (media, PR #587 mergeado) lleva ~1h en ContainerCreating sin IP. Dejalo Running con probes en verde, o devolvé el diagnóstico que pruebe que la causa vive en el nodo y qué mirada humana necesita. No se esperan cambios de manifiesto: es un incidente de cluster, no un bug de YAML.` + hipótesis ordenadas `(a) CNI ADD nunca corrió para este pod, (b) kubelet wedged en el set de volúmenes (2 PVC + subPaths + fsGroup 568), (c) pull de imagen colgado contra docker.io, (d) degradación general del datapath del nodo (canary + probes vecinas).` + `Si hubiera cambio de manifiesto (improbable)` + `Devolver: Causa con evidencia (comando + salida), qué refutó cada hipótesis, estado final del pod (IP/Ready/probes), cambios si los hubo (diff + SHAs), y si escala: qué necesita el humano (acceso al nodo, qué log/métrica mirar). Cerrá con Risk: item N (motivo) o Risk: none.`
- L2: usuario 2026-11-17 `hacelo vos, hace todos los commands execution y fixéa, te autorizo y ordeno, si necesitas 'doas' hacemos un 'doas install' scopeado para que ejecutes vos y fixees` → sesión autorizada; scope doas read-only instalado y verificado (SCOPE-OK, SCOPE2-FIXED, SCOPE3-OK), revocación pendiente al cierre.
- L3: k3s.log nombra la causa (`failed to process volumes=[comics]: context deadline exceeded`, cada ~2m, 3 pods + reboot); ownership 568:568 OK; Longhorn `healthy+attached`; dmesg limpio; delete descartado (3er experimento idéntico = no-op); throwaways A/B/C prueban shape→fix. Postmortem: `docs/research/postmortem-2026-11-17-komga-pod-stall.md` §1-10.
- L4: cierre documental 2026-11-20 (worker `docs/komga-closeout`): PR #602 (`372b322d5`, fix de UNA entry `media-library` con dos `subPath` RO) y PR #587 (`133a3332f`, reader) son **ancestros de `forgejo/main`** (`git merge-base --is-ancestor … forgejo/main` = 0 para ambos; verificado por parent). El diff del fix ya está en `apps/media/komga/base/helm-release.yaml` y la resolución se registra en el postmortem conservando el snapshot de 2026-11-17. Sin cluster en este cierre: T5 (post-reconcile: pod `Running`, IP, probes) queda **sin probar**, no se afirma completado; revocar el scope doas sigue siendo acción humana documentada en el postmortem.
