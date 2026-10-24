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
- Skills: **no existe** skill dedicada `local-test`/K3D en el ecosistema gentle-shell/Pi actual (catalog: `worktrunk-tea-flow`, `gitops-knowledge`, `gitops-cluster-debug`, `gitops-repo-audit`, etc.). Otras referencias: Kyma `local-kyma` (ARCHIVED), `flux-local-dev` (usa Kind), `soperator local-dev` (usa Kind).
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

1. Crear skill `local-test` (o extender `worktrunk-tea-flow`/`gitops-knowledge`) con el ciclo create→bootstrap→validate→delete.
2. Task ODD: T7 — clúster K3D de test, aplicar manifests, validar CNPs, destruir.
3. Definir rama de test (p. ej. `pr/agentic-k3d`) y flujo de PR a esa rama.
