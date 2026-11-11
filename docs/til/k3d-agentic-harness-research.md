# Deep Research — K3D Integration for the Agentic Homelab Workflow

> Reporte de investigación (read-only). No se creó ni instaló ningún clúster en esta sesión.

## Contexto

Homelab K3s de un solo nodo, GitOps con Flux, Cilium como CNI, SOPS + Teller para secretos. El flujo agéntico (Pi/gentle-shell, ODD, worktrunk) exige validar manifiestos y políticas antes de mergear a `main`, porque un `kubectl apply -f` manual es revertido por Flux en el próximo ciclo de reconciliación.

El usuario quiere evaluar **K3D** como clúster de pruebas desechable para este propósito, y cómo integrarlo en el workflow agéntico sin fricción.

## Objetivo del research

Determinar la arquitectura y el flujo de trabajo óptimos para usar K3D como entorno de validación pre-merge.

## Bloque A — Ciclo de vida del clúster K3D

### A1. Creación y destrucción automatizada

**Comandos oficiales (fuentes: k3d.io):**

- Crear clúster: `k3d cluster create <name> [flags]`
- Flags relevantes: `-s, --servers int`, `-a, --agents int`, `--k3s-arg ARG@NODEFILTER` (pasa args a k3s), `-p, --port [HOST:][HOSTPORT:]CONTAINERPORT[/PROTOCOL][@NODEFILTER]`, `--no-lb`, `--kubeconfig-update-default`, `--kubeconfig-switch-context`, `--api-port`, `--wait` (default true).
- Ejemplo de multi-nodo (1 server + 2 agents): `k3d cluster create homelab-agentic-dev --servers 1 --agents 2 -p "8082:30080@agent:0"`.
- Para Cilium en K3s-in-Docker (equivalente a los flags de Cilium, ver Bloque C): `--k3s-arg '--disable=servicelb@server:*'`, `--k3s-arg '--disable=traefik@server:*'`, `--no-lb`, `--k3s-arg '--disable-network-policy@server:*'`, `--k3s-arg '--flannel-backend=none@server:*'`, y para kube-proxy-free: `--k3s-arg '--disable-kube-proxy@server:*'`.
- Kubeconfig: variable de entorno `K3D_KUBECONFIG` (default `${HOME}/.kube/config.k3d`); `--kubeconfig-update-default` (default true) + `--kubeconfig-switch-context` (default true).

**Destrucción limpia:**

- `k3d cluster delete <name>` (o `k3d cluster delete --all`).
- Limpieza de objetos Docker residuales: `docker system prune -f --all`, `docker system prune -f --volumes`.

**Scripts comunidad:**

- `turing85/k3d-cluster`: scripts `scripts/create-k3d-cluster.sh`, `scripts/stop-k3d-cluster.sh`.
- gist `pault-tech`: setup local k3d + git server + Flux bootstrap (patrón válido para testing local de Flux).

**Repo actual:** no hay scripts ni Makefile targets de K3D (verificado con `rg -il k3d` sobre `scripts/`, `docs/`, `.agents/`).

### A2. Integración con Flux

- `flux bootstrap git --url=<url> --branch=<branch> --path=<path>` — el flag `--branch` (default `main`) define la rama a la que se commitean los manifests de Flux y contra la que se sincroniza.
- `GitRepository` (source): `spec.ref.branch: <branch>`.
- `Kustomization`: `sourceRef: kind: GitRepository ...` + `spec.decryption.secretRef.name: sops-age` con provider `sops` (vía `flux create kustomization <name> --source=... --path=... --prune=true --interval=10m --decryption-provider=sops`).
- Pre-requisitos: `flux check --pre` (K8s >= 1.25).

### A3. Validación de Cilium y CNPs

- Instalar Cilium sobre K3s (K3D es K3s-in-Docker, por lo que los flags de Cilium aplican): `INSTALL_K3S_EXEC='--flannel-backend=none --disable-network-policy' sh - < <(curl -sfL https://get.k3s.io)`, + `--disable-kube-proxy` si se usa kube-proxy-free.
- Instalar Cilium: `cilium install <version> --set=ipam.operator.clusterPoolIPv4PodCIDRList="10.42.0.0/16"`.
- Validar: `cilium status --wait`; `cilium connectivity test`; **CNP**: `cilium-dbg preflight validate-cnp` (verifica policies deployadas, exit 1 si inválidas).
- Caveats K3D: BPF mount en K3D (discussion k3d-io#479) → custom CLI (cilium-cli PR #440) o bind-mount; kube-proxy full replacement requiere Host-Reachable Services: Linux >= v4.19.57 / v5.1.16 / v5.2.0 (recom. v5.3+).
- Helm para kube-proxy replacement: `helm install cilium cilium/cilium --version 1.20.0 --namespace kube-system --set kubeProxyReplacement=true --set k8sServiceHost=... --set k8sServicePort=...`.

### A4. Manejo de SOPS

- Age key: `kubectl -n flux-system create secret generic sops-age --from-file=age.agekey=./age.agekey`; el `Kustomization` referencia `spec.decryption.secretRef.name: sops-age`.
- No hay incompatibilidad conocida K3D/SOPS. El Secret vive dentro del clúster (nunca en el repo).

### A5. Integración con el harness agéntico

- Comandos que un agente debe orquestar: `k3d cluster create|delete`, `flux bootstrap git|check|create source git|create kustomization|reconcile`, `cilium install|status|connectivity test|preflight validate-cnp`, `kubectl` (vía kubeconfig/contexto K3D), `kubectl -n flux-system create secret generic sops-age`.
- Skills: **no existe** skill dedicada `local-test`/K3D en el ecosistema gentle-shell/Pi actual (catalog: `worktree-lifecycle`, `gitops-knowledge`, `gitops-cluster-debug`, `gitops-repo-audit`, etc.). Otras referencias: Kyma `local-kyma` (ARCHIVED), `flux-local-dev` (usa Kind), `soperator local-dev` (usa Kind).
- ODD: sugerencia de tarea T7 (crear clúster → aplicar → verificar → destruir).

### A6. Comparación con alternativas

- **K3D**: K3s in Docker; rápido, lightweight; **máxima paridad con K3s prod** (mismo distribution). Caveat: Cilium docs asumen runtime distinto (Kind) → flags/quirks.
- **Kind**: K8s in Docker; K8s team usa Kind para testear K8s; startup ~20s; robusto; containerd. **Flux recomienda Kind** para local dev de Flux.
- **Minikube**: VM; lento; memory fixed; menos paridad.

## Entregable esperado (mapeo al research)

| Entregable | Estado |
|---|---|
| Flujo de trabajo recomendado | Redactado en Bloques A–F |
| Scripts o comandos exactos | Redactados (ver arriba) |
| Integración con harness agéntico | Redactada (Bloque E) |
| Tabla comparativa | Redactada (Bloque F) |
| Riesgos y mitigaciones | En Veredicto |
| Veredicto | Síntesis final |

## Instrucciones para el agente (cumplidas)

- Read-only: ✓ (no se instaló K3D ni se creó clúster).
- Fuentes oficiales consultadas: k3d.io, fluxcd.io, docs.cilium.io, GitHub (cilium/cilium, k3d-io/k3d, fluxcd/flux).
- Puntos no documentados → marcados como **UNKNOWN** (ver Veredicto / notas).

## Veredicto

**¿Es K3D la herramienta correcta para el flujo de validación pre-merge?**

- **Sí, con matices.** K3D es la mejor opción para este homelab porque corre el **distribution real K3s** (paridad con el clúster prod) dentro de Docker, con Cilium, SOPS y Flux compatibles. Velocidad de ciclo create→test→delete comparable a Kind.
- **Kind** es la recomendación explícita de Flux para *local dev de Flux* (`flux-local-dev`, `soperator local-dev`, docs Flux), y corre K8s upstream en contenedor — pero para *paridad con K3s prod + Cilium*, K3D gana.
- **Minikube** queda descartado para este caso (VM → más lento, menos paridad).
- **Pendiente (UNKNOWN en la práctica):** validar end-to-end (create K3D → Cilium install → bootstrap Flux apuntando a rama de test → aplicar CNPs → SOPS decrypt → delete) en la máquina real; los comandos exactos están recopilados y son accionables.

## Riesgos y mitigaciones (K3D + Cilium + SOPS + Flux)

- BPF mount en K3D → custom CLI / partial kube-proxy replacement.
- Kernel < v5.3 para Host-Reachable Services (kube-proxy full).
- Flux en K3D con git server local (patrón gist).
- `kubectl apply` manual revertido por Flux → el cluster de test debe ser el destino de los reconcilios (branch de test).

## Próximos pasos sugeridos

1. Crear skill `local-test` (o extender `worktree-lifecycle`/`gitops-knowledge`) con el ciclo create→bootstrap→validate→delete.
2. Task ODD: T7 — clúster K3D de test, aplicar manifests, validar CNPs, destruir.
3. Definir rama de test (p. ej. `pr/agentic-k3d`) y flujo de PR a esa rama.

## Hallazgo T3.4 — delegación cgroup obligatoria en rootless podman sin systemd (2026-10-24)

**Síntoma:** `k3d cluster create` revierte en ~2s con `node ... not running`, exit 1, sin logs de k3s.

**Causa (verificada):** k3d inyecta `/bin/k3d-entrypoint.sh` en el nodo (ausente en la imagen `rancher/k3s`, presente en el contenedor; `podman diff` muestra los 4 scripts). El entrypoint corre helpers con `|| exit 1`; el helper cgroupv2 hace `mkdir /sys/fs/cgroup/init` + escribe `subtree_control` bajo `errexit`. Ese `mkdir` da Permission denied en este host (verificado: trivial, kubepods, y desde la shell propia), y kubelet además necesita `/dev/kmsg` + mkdir kubepods (resuelto con flags userns en `up`: `KubeletInUserNamespace`, `cgroups-per-qos=false`, `enforce-node-allocatable=` vaciado — con eso k3s llega a API lista en podman rootless puro).

**Mecanismo:** container-root mapea al uid host no-privilegiado vs cgroupfs propiedad de root del init userns; las caps no cruzan userns. Los contenedores del usuario caen en el cgroup de la sesión (aquí `/3`, root-owned). Sin root del host no hay forma user-space de auto-delegarse → **host-root MANDATORIO para el path k3d en este host** (el raw-podman con flags userns sí funciona; lo que exige root es el entrypoint de k3d).

**Riesgos del socket podman rootful (opción recomendada, efímera):** quien accede al socket = root efectivo (contenedores privileged reales con mounts del host; bajo rootful, `--privileged` de k3s es privilegiado de verdad, no confinado por userns). Mitigaciones: socket solo root:`aner` 660 sin TCP, daemon vivo solo durante el loop (start → loop → stop, nunca servicio persistente), imágenes confiables (las mismas de prod), teardown siempre (`k3d:down` verifica lista vacía).

**Alternativas:** (a) delegación persistente de un leaf (mkdir + chown aner + `+cpu +cpuset +io +memory +pids` en `subtree_control` + persistencia OpenRC vía `/etc/local.d`): menor privilegio (solo gestión cgroup, no root), pero no verificada aquí y frágil (cgroupfs se recrea en cada boot; hay que confirmar dónde podman ubica los contenedores); (b) entrypoint custom que saltee el helper: k3d no lo soporta; (c) otro runtime (kind/k3s directo): el mismo kubelet choca con el mismo cgroup — no evita el root.

**Decisión:** socket rootful EFÍMERO por corrida, gestionado como servicio manual (OpenRC hoy: `podman-rootful-k3d` start/stop; systemd mañana: unit root manual) — determinista, ventana acotada, cero cambios al workflow rootless diario. Delegación persistente queda como hardening posterior.

**Chain OpenRC (hoy; humano, con sudo; el agente no ejecuta nada de esto):**

Tu servicio OpenRC de usuario (`podman-api`, daemon como aner) confirma el diagnóstico — ningún root en el path actual — y fija restricciones: no se toca ese servicio, el socket rootful va en un path distinto, sin persistencia.

```bash
# 0. Diagnóstico (sin root): debe fallar hoy
mkdir /sys/fs/cgroup/k3d-write-probe && rmdir /sys/fs/cgroup/k3d-write-probe
# 1. Una vez (root): servicio root MANUAL — jamás agregarlo a un runlevel
sudo tee /etc/init.d/podman-rootful-k3d >/dev/null <<'EOF'
#!/sbin/openrc-run
name=$RC_SVCNAME
description="Ephemeral rootful Podman API for k3d validation loops (manual runs only)"
command="/usr/bin/podman"
command_args="system service --time 0 unix:///run/podman-rootful/podman.sock"
command_background="yes"
pidfile="/run/podman-rootful/podman-rootful-k3d.pid"
output_log="/var/log/podman-rootful-k3d.log"
error_log="/var/log/podman-rootful-k3d.err"
start_pre() {
    checkpath --directory --owner root:aner --mode 0750 /run/podman-rootful
}
start_post() {
    # El daemon crea el socket de forma asincrónica; sin espera, el chown corre
    # antes de que exista y OpenRC aborta el servicio (race real, T3.4 2026-10-25).
    i=0
    while [ ! -S /run/podman-rootful/podman.sock ] && [ "$i" -lt 30 ]; do
        sleep 1
        i=$((i + 1))
    done
    chown root:aner /run/podman-rootful/podman.sock
    chmod 0770 /run/podman-rootful/podman.sock
}
EOF
sudo chmod +x /etc/init.d/podman-rootful-k3d
# OJO paste: el `EOF` final debe quedar en columna 0, sin espacios antes ni después;
# si tras Enter el shell queda en el prompt de continuación, es eso (Ctrl+C y reintentar,
# o crear el archivo con `sudo nano` y pegar el contenido ahí, que no usa heredoc).
# 2. Por corrida de validación (desde el worktree del slice; comandos de a uno, leyendo cada salida):
sudo rc-service podman-rootful-k3d start
ls -l /run/podman-rootful/podman.sock   # dueño root:aner, modo 0770; si no, revisar start_post
id aner | grep -o 'aner' > /dev/null || echo "AVISO: aner no está en el grupo aner (revisar socket)"
export DOCKER_HOST=unix:///run/podman-rootful/podman.sock DOCKER_SOCK=/run/podman-rootful/podman.sock SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
mise exec -- k3d cluster list            # pre-check de conectividad (lista vacía OK; error acá = frenar)
mise run k3d:up
ls -t .k3d-*.kubeconfig                  # TIENE que mostrar UN archivo; si falla el glob, ABORTAR (no seguir)
mise exec -- flux --kubeconfig .k3d-feat-k3d-testing-infrastructure.kubeconfig install
mise run k3d:validate -- apps/observability/ntfy/base/security/ntfy-server-auth.yaml
mise run k3d:down
sudo rc-service podman-rootful-k3d stop
ss -lx | grep -c podman-rootful || true   # 0 esperado
# (Todo en UNA línea de export: en zsh, partirlo en varias deja vars sin exportar y los
#  hijos no las ven. kubeconfig con nombre LITERAL, no $(ls...): en zsh un glob sin match
#  aborta o deja sustitución vacía y flux caería al contexto default = prod. Lección T3.4.)
# Verificado 2026-10-24 por el humano: `--time 0` ES el flag correcto (desactiva el
# timeout; default 5s). Tu servicio de usuario ya lo tiene bien: sin riesgo de
# idle timeout a mitad del loop.
```

**Variante systemd (post-migración Arch):** socket diario → `systemctl --user enable --now podman.socket` (+ `loginctl enable-linger $USER` si hay uso headless/SSH); el init.d de usuario se retira. Daemon de validación → `/etc/systemd/system/podman-rootful-k3d.service` (manual `sudo systemctl start/stop`, nunca enable):

```ini
[Unit]
Description=Ephemeral rootful Podman API for k3d validation loops (manual only)
After=network.target
[Service]
Type=simple
ExecStartPre=/usr/bin/install -d -m 0750 -o root -g aner /run/podman-rootful
ExecStart=/usr/bin/podman system service --time 0 unix:///run/podman-rootful/podman.sock
ExecStopPost=/bin/rm -rf /run/podman-rootful
[Install]
WantedBy=multi-user.target
```

Mismas vars, mismo loop. Cambio esperado: el probe de escritura PASA (systemd delega la sesión de usuario) y el loop debería ir verde; re-correr cierra T3.4 y el UNKNOWN del Veredicto. Plan de migración = checklist sin código: (1) unit de usuario + linger, (2) unit root, (3) re-run + evidencia, (4) retirar init.d de usuario. La migración del k3s prod queda fuera de este ODD.

**Checklist de migración (¿tenemos todo? sí para el loop; el resto son verificaciones en el host nuevo):**

Pre-migración (capturar en este host OpenRC antes del reinstall):

- `podman --version` + `podman info --format '{{.Host.CgroupManager}} {{.Host.CgroupVersion}}'` (referencia: qué manager/versionanda hoy).
- `podman images --format '{{.Repository}}:{{.Tag}}'` (lista a re-bajar en Arch: k3s 1.34.5, k3d-tools 5.9.0; cilium 1.20.3+operator+envoy los baja `cilium install`).
- Copia de `/etc/user/init.d/podman-api` (se retira; su reemplazo es la user unit).
- Salida del loop cuando corra (baseline de comparación post-migración).

Post-migración (Arch+systemd), en orden:

1. `systemctl --user enable --now podman.socket` (+ `loginctl enable-linger $USER` si hay SSH/headless); verificar socket vivo y `echo $XDG_RUNTIME_DIR`.
2. Instalar la unit root de validación (contenido arriba); NUNCA enable — start/stop manual por corrida.
3. Diagnóstico: `mkdir /sys/fs/cgroup/k3d-write-probe && rmdir ...` debe PASAR (si falla, revisar `Delegate=` en `user@UID.service` — único desvío previsto; el probe fail-fast de `up` lo canta antes de gastar tiempo).
4. `mise run k3d:up --dry-run` (wiring), luego `mise run k3d:loop` (verde esperado).
5. Registrar evidencia (up/validate/down) y cerrar T3.4; el UNKNOWN del Veredicto se cierra con esa corrida.

Incógnitas que solo se resuelven en el host nuevo: versión exacta de podman en Arch (el flag `--time` es estable desde 4.x, igual verificar help), si Omarchy trae el user socket activo por defecto, y cualquier particularidad cgroup v1/v2 (podman 5.3+ lo maneja; si no, el probe lo canta).

**Verificación esperada:** `up` pasa prereqs (incl. probe de escritura), `cilium install 1.20.3`, `validate` (check-pre, status, dry-run de CNPs, connectivity, SOPS), `down` deja `k3d cluster list` vacío. Gap remanente conocido: bootstrap Flux contra Forgejo requiere credencial no-secreta provista por humano (el loop documenta reconcile-only sin ejecutarlo).

### Modelo de costos temporales (worktree + loop k3d)

Pregunta: ¿cada worktree paga minutos de loading, o es solo la primera vez?

- **Creación del worktree (`wt switch -c`): segundos.** Son hardlinks de git; los minutos no son del worktree sino del runtime k8s.
- **Una sola vez por daemon (caché en su storage):** pulls — k3s (~250MB), k3d-tools, cilium 1.20.3 + operator + envoy, imágenes de flux. El daemon rootful tiene storage propio (de root), separado del de usuario: aunque tu podman ya tuviera todo, el rootful re-bajó su copia en la primera corrida. No hacer `image/system prune` entre corridas o se vuelve a pagar.
- **Cada corrida (inevitable, acotado):** boot de k3s ~5-10s; rollout de cilium ~1-2 min; `flux install` ~1-2 min; **`cilium connectivity test` varios minutos — es el test mismo, no overhead**; `down`/teardown segundos; `up --dry-run` instantáneo (sin daemon, ideal para iterar la chain).

Proyección con daemon calentado: loop completo ≈ 8-12 min, ~70% el connectivity test. Si ves descargas de nuevo, algo limpió el storage.

### ¿Por qué dos daemons podman? ¿No alcanza con uno?

Sí, es lógico — con roles distintos. Topología decidida:

- **Usuario/rootless (siempre prendido):** el daily driver. Contenedores confinados por userns y — decisivo — es el socket que usan los **Forgejo runners** (`apps/forgejo-runner` monta el socket de usuario). Mover todo a rootful rompería ese modelo: los jobs de CI correrían como root del host, un riesgo mayor que cualquiera de los discutidos acá. Todo el estándar del repo (podman-first, Fase 0) está construido sobre rootless.
- **Rootful efímero (manual, solo para el loop k3d):** existe únicamente porque en este host (OpenRC sin delegación cgroup) k3d no arranca nodos rootless. Se prende por corrida y se apaga; nunca en boot, nunca TCP, socket en path distinto.

Costo real de la duplicación: unos pocos GB en un disco con cientos libres (medido: /home con 325G libres); cada daemon GCea su storage sin interferir. Antipatrones explícitos: jamás auto-start del rootful, jamás exponerlo por TCP, jamás apuntar trabajo diario o CI a él.

Revisitar post-migración Arch+systemd: con delegación nativa, el loop podría correr rootless (path primario de la doc k3d) y el rootful volverse innecesario. Decidir con evidencia: una corrida rootless verde lo jubila; si no, se queda como está.

### `cilium install` hornea el endpoint del API (loop 3 rojo por esto)

El CLI auto-detecta el endpoint desde el kubeconfig y lo escribe en `KUBERNETES_SERVICE_HOST/PORT` de los manifiestos (render-proven sin clúster: hornea la LAN IP del host; online contra k3d horneó `0.0.0.1:<mapped-port>` → operator CrashLoop `connection refused`, agent Pending, validate muere en `cilium status --wait`). La server URL de k3d es solo-externa. Fix: `--set k8sServiceHost=127.0.0.1 --set k8sServicePort=6443` (render-verificado, todas las ocurrencias cambian). Válido solo porque los 3 workloads cilium corren `hostNetwork` (render-proven: agent, operator y envoy), k3s escucha en `[::]:6443`, y `127.0.0.1` está en los SANs del serving cert. Diagnóstico barato, sin clúster: `cilium install --dry-run | grep -A1 KUBERNETES_SERVICE_HOST`.

### Connectivity: 2 fallos de plataforma, no de nuestras policies (loop 6)

`cilium connectivity test` en k3d+podman+KPR: 77/79. Los 2 fallos (pod-to-hostport exit 7 → `10.89.0.3:4000`; pod-to-service timeout bajo policy) tienen correlates upstream exactos: cilium/cilium#41979 (mismo test, mismo exit, mismo target, con KPR; cerrado como environment-specific kind+Podman) y cilium-cli#399 (timeouts pod-to-service como flake conocido). Stage 3 (nuestras CNPs) verde; stage 4 testea a Cilium sobre la plataforma, no nuestras policies. Re-evaluar si cambia la plataforma (systemd/rootless), la versión de Cilium, o si un re-run muestra flake (mismos 2 = sistemático).
