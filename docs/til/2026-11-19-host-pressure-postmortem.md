# Postmortem: host pressure 2026-11-19 (83% RAM, swap llena, load 17/12)

## Context

Host con 27Gi RAM (máquina de 32GB) al 83%: `free` 20Gi used, 1.6Gi free,
swap 3.9/4.0Gi llena, `load 17.15` en 12 hilos. Síntoma: lag generalizado con
picos de CPU en 2-3 threads al 100% mientras el resto parecía fluido.
Sospecha inicial: suboptimización reciente del flujo K3D Cluster Isolation +
falta de cache en 4 Actions + posible necesidad de bloquear `k3d create` por
worktree. Sesiones vivas: ~11-12 Gentle Shell, 14 procesos `pi`, Zen + Cute
Browser + KeePassXC + free tube windows, 2 jobs de Forgejo Actions vivos.

Medición read-only del día (sin tocar worktrees ni clusters):

- `k3d cluster list` → vacío (0 clusters). Solo fósil
  `~/.kube/config.k3d-feat-cilium-update` del 3-nov (naming viejo).
- `podman ps` → searxng, crw + 2 tasks
  `FORGEJO-ACTIONS-TASK-13327/13328` (Lint-signal, Kernel-range).
- `podman stats` → esos 2 jobs marcan 17765% y 28463% CPU con 645-657MB
  c/u, 265-267 PIDs y ~40GB BLOCK IO.
- Top: `k3s-server` 1.8GB/32% CPU, `cilium-agent` 364MB/89.8% CPU,
  `postgres` x2 ~500MB c/u al 93% CPU, 14x `pi` de 170-450MB c/u,
  `victoria-metrics` 615MB, `rustfs` 431MB.
- 118 worktrees registrados en `.git/worktrees`, 0 clusters k3d.

## Surprise

1. **K3D no es el culpable de hoy.** Con la lista vacía, ningún nodo k3d
   consume RAM. El residuo real del lane es disco + confusión, no RAM:
   el kubeconfig dedicado nunca se borra (`instant:45-46` lo crea,
   `instant:55-60` y `down:31-37` no lo borran, `.gitignore:53-56` lo
   esconde) y hay doble esquema de naming (skill `§70`
   `config.k3d-$SLUG` vs tasks `up:105`/`instant:45` con otro path).
   `down:36` deja `image/volume prune` a manual. Nada de eso explica 20Gi.
2. **Los % de CPU de CI son un artefacto de medición.** 17765% no es "177
   cores": es la suma de cientos de `kustomize/tar/grep/python` de vida
   corta dentro del contenedor del job. Precedente medido:
   `docs/til/2026-11-14-ci-cache-cpu-recurrence.md:11` (11480%/37190%,
   530 PIDs, 14.7GB/112GB en 1 min). Leerlo como "un job come 177 cores"
   desvía el diagnóstico.
3. **La ganancia de cache nunca aterrizó.** `pr-gate.yaml` tiene 11 jobs,
   9x `mise install --locked` idénticos, cero `actions/cache`, `/tmp`
   efímero por job, triple render, y cero `concurrency:` — cada
   `synchronize` re-paga todo. `odd/tasks/ci-cache.md:18` (T3) lo admite:
   `actions/cache` y coalesce de renders quedaron como follow-up.
   `capacity: 2` (`helm-release.yaml:215`) vs README que sigue diciendo 3.
4. **N=3 y single-writer son prosa.** `k3d-local-dev SKILL.md:63`,
   `k3d-instant-validation.md` S8, `agent-churn-guards.md` T7
   `in_progress`: nada cuenta clusters activos ni serializa lanes. 118
   worktrees, cero lock. El techo nunca se probó en vivo (L11
   human-gated).
5. **El 90% de `cilium-agent` es el mayor consumidor evitable.**
   Config estática (`helm-release.yaml`): `monitorAggregation: none`
   (:197) + `events drop/policyVerdict/trace: true` (:199-205) +
   `debug verbose: datapath` (:206-208) + `kubeProxyReplacement: true`
   (:85) + `hostLegacyRouting: false` (:195) = todo el tráfico del nodo
   por hooks con notificación por evento a userspace. Hipótesis ordenadas
   (explorer `mwnm7mf4-2-xllq`): H1 flood eventos datapath, H2 Hubble
   `flow/tcp/http` + 5 scrapes cada 30s sin presupuesto de cardinalidad,
   H3 policy/identity churn (49 CNPs + 9 CCNP, `identityManagement: agent`,
   precedente CT 257k entradas). Trampa: el DS no lleva checksum del
   ConfigMap (`docs/til/2026-11-15-cilium-config-needs-agent-restart.md`),
   así que el PID 8270 puede correr config anterior al YAML.
6. **Este worktree (`perf/host-pressure-k3d-ci`) está limpio.** Su único
   contenido es el tracker ODD (commit `d812424e`, 30 líneas,
   base-integrity PASS vs `forgejo/main@fde3f0175`). La presión viene del
   host (prod + sesiones + swap), no de archivos de este worktree.

## What to do next time

- Ante "lag + %CPU absurdos": `free + swap`, `k3d cluster list`,
  `podman stats --no-stream`, `ps -eo pid,comm,%mem,%cpu,rss --sort=-%mem`
  antes de culpar al último cambio. Swap llena + load > nproc = presión
  de memoria, no un thread caliente.
- No leer `podman stats CPU%` como cores: pedir PIDs + BLOCK IO + duración.
- Cerrar el loop de docs: cache persistente + `concurrency:` +
  `capacity` sin drift + guard N=3 real + `rm` del kubeconfig en `down` +
  panel/alerta de CPU de `cilium-agent` (hoy no existe:
  `cilium-rules.yaml:22-60` no mide CPU).
- Confirmación read-only pendiente (T3): `cilium-dbg config --all |
  grep -Ei 'monitor-aggregation|debug-verbose'`, `pidstat -p 8270 1 60`
  buscando sierra de 30s, y `cilium-dbg status --verbose` +
  `policy_regeneration_total` en dos muestras de 10s.
