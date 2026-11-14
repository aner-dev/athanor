# Deadlock de DNS de host: el host resolvía contra un ClusterIP que necesitaba al host para existir

Fecha: 2026-11-14. Host: Artix + OpenRC (`PID 1 = init`, sin `systemd-resolved`).
Cluster: k3s single-node + Cilium 1.20.4. Incidente real, no simulacro.

## Lo que viste (evidencia, no interpretación)

- `kgp -A`: todo `Unknown` (blocky, cilium, coredns, flux, longhorn, media). Blocky `0/1 Unknown, 17 restarts, 12d`.
- `kgp -n kube-system -w` colgado 6+ min. `rcs k3s restart` no cambió nada.
- `kdp cilium-dv5qb`: `cilium-agent` terminado `exit 255`, `Per listener queue is full, dropping message` (tormenta, no causa).
- Evento que manda: `FailedCreatePodSandBox ... failed to get sandbox image "rancher/mirrored-pause:3.6" ... lookup registry-1.docker.io: Try again` (x26 en 7m).
- `/etc/resolv.conf` del host: `nameserver 10.43.174.174 # blocky ClusterIP`. Se rompió al agregar upstream (`1.1.1.1`, luego `9.9.9.9`).
- CCNP: PR #461 (`fix/ccnp-dns-clusterip-lane`, `81ff3049`, 2026-11-13, `aner-dev`) ya mergeado como `c5df5f20`. Agrega `toCIDRSet 10.43.0.0/16 :53` y `10.43.0.1/32 :443/:6443`. Ensancha, no restringe.

## El ciclo (dibujalo de memoria antes de seguir)

```
host resolv.conf → 10.43.174.174 (Blocky ClusterIP)
  → necesita endpoints + Cilium + sandbox kubelet
    → kubelet necesita pause:3.6
      → containerd necesita resolver registry-1.docker.io
        → vuelve a resolv.conf → timeout
```

Sin sandbox no hay Cilium nuevo, sin Cilium no hay red de pods, sin red no hay Blocky, sin Blocky no hay DNS. `restart k3s` reintenta el mismo ciclo. `Unknown` = "kubelet no puede afirmar estado porque no hay sandbox/CNI", no "crash de app".

## Dos capas, no una (la confusión que te frenó)

1. **Pod → ClusterIP** (arreglada por #461): el pod discaba `10.43.0.10:53`, la regla vieja solo matcheaba identidad `k8s-app: kube-dns`, Cilium lo veía `world` → `deny`. Fix = lane por dirección + lane por identidad juntas.
2. **Host → ClusterIP** (tu outage de hoy, NO arreglada por #461): el host no pasa por esa política de forma útil cuando el agente está caído — no hay datapath que entregue el ClusterIP. Ninguna CCNP te salva acá. Se arregla en el host, no en el cluster.

Pregunta trampa: ¿por qué Blocky anduvo semanas y cayó hoy? Porque la fragilidad era latente. Mientras `pause` estaba en caché y Cilium vivo, el host nunca necesitaba resolver nada externo. Hoy que hizo falta re-pull, se reveló.

## Regla para llevarte

**Nada que necesites para levantar red y DNS puede depender de red y DNS del cluster.**

- Host DNS nunca solo ClusterIP. `blocky primero + 9.9.9.9 segundo` preserva adblock y te deja sobrevivir; `options timeout:1 attempts:2` para no comerte 5s por query. Hacelo persistente (`resolvconf.conf`, no solo memoria) o el próximo reboot lo pierde.
- Bootstrap en caché: `pause`, `cilium`, `blocky` pineados antes de tocar CNI/DNS.
- Forgejo registry como mirror es para workloads; para `pause`/CNI el mirror tiene que estar fuera del CNI o es el mismo deadlock con un eslabón más. Por eso mirrors (G1-G5 de `oci-mirror-execution.md`) van antes que Blocky `hostNetwork` DaemonSet. El DaemonSet te saca del datapath para DNS pero igual necesita imagen + reescribir forward `192.168.100.242` → IP nodo y CNPs.

## Active recall (tapá y respondé)

1. Sin mirar: ¿qué evento de kubelet prueba que el problema era pull de sandbox y no policy deny? ¿Qué imagen y qué dominio fallaban?
2. ¿Por qué `restart k3s` no podía funcionar, en una frase con el ciclo?
3. ¿Por qué #461 no es la causa aunque se mergeó ayer? ¿Qué cambia: ensancha o restringe?
4. Si ponés `9.9.9.9 primero`, ¿qué ganás y qué perdés vs `blocky primero + 9.9.9.9 segundo`?
5. Nombrá el orden correcto de hardening (3 pasos) y por qué el DaemonSet va último.
6. ¿Qué significa `queue is full, dropping message` + `exit 255` en este contexto: causa o síntoma? ¿De qué?

## Referencias

- `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml:12-25,71-78`
- `infrastructure/controllers/extended/networking/blocky/base/helm-release.yaml:27,43-45,91-93`
- `infrastructure/controllers/extended/networking/cilium/production/configmaps/coredns-configmap.yaml:33` (`forward . 192.168.100.242`)
- `odd/tasks/ccnp-dns-clusterip-lane.md` L18 (merge `c5df5f20`, PR #461), `docs/til/2026-11-13-clusterip-evaluated-as-world.md:78-84`
- `sysadmin/docs/guides/arch-systemd-deployments.md §6` (nota Artix/OpenRC + future ops host DNS)
