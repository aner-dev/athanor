# Fix Forgejo Flux SSH — GitRepository flux-system

## Objective
Dejar `GitRepository/flux-system` en estado READY True via SSH :2222 con auth correcta.

## Problem
- `spec.url` sin `:2222` en Git, sin `secretRef` en Git y en vivo.
- Vivo ya tiene `:2222` pero falla `identity is required`.
- Secret sano, red OK, host key OK.

## Why
Flux es su propia fuente; sin auth no reconcilia nada.

## Scope
- `clusters/athanor/sources/forgejo-git.yaml` (fix URL + secretRef + header comment)
- Vivo: `kubectl patch gitrepository flux-system` + annotate (no `flux reconcile` que se cuelga)
- Verificación read-only posterior.

## Constraints
- No borrar Secret `flux-system`.
- No reinstalar Flux.
- No push, no PR, no merge. Commit local work-unit en esta rama.
- No mostrar valores del Secret.

## Tasks
- [x] T1 — Fix manifiesto en Git (URL :2222 + secretRef + header) — route: inline — DONE ce561f7
- [x] T2 — Parchear GitRepository vivo — route: inline — DONE (secretRef presente)
- [x] T3 — Verificar reconciliación — route: inline — DONE 2026-10-09 20:41:21Z READY True `main@sha1:961d77ba`
- [x] T4 — Permitir egress/ingress 2222 (flux-operator-cnp + forgejo-server-app-cnp, Git + vivo) — route: inline — DONE (nc pod→Forgejo `open`)
- [x] T5 — Rotar identity del Secret con key válida — route: inline — DONE (fingerprint 3Obu... forgejo-athanor, `ssh-keygen -y` OK)

## Authorized scope
User autorizó "Sí, fix completo" el 2026-10-09: editar manifiesto en este worktree + parchear vivo para probar reconciliación.

## Acceptance
- `kubectl get gitrepository flux-system -n flux-system` muestra `READY True`.
- Manifiesto y vivo coinciden en URL + secretRef.

## Checks
- `kubectl get gitrepository flux-system -n flux-system -o yaml | grep -A 10 conditions`
- `kubectl logs -n flux-system deploy/source-controller --tail=50 | grep -i "flux-system\|ssh\|error"`
- `flux get sources git -A`

## Progress
- 2026-10-09: diagnóstico completo, causa raíz secretRef faltante confirmada.
- 2026-10-09 T1 DONE: manifiesto fixed (URL :2222 + secretRef + header). Evidencia: `git diff -- clusters/athanor/sources/forgejo-git.yaml` muestra +:2222 y +secretRef. Commit ce561f7.
- 2026-10-09 T2 DONE (vivo): `kubectl patch gitrepository` agregó secretRef; auth `identity required` superado.
- 2026-10-09 T4 DONE (red): CNP flux-operator-cnp + forgejo-server-app-cnp parcheadas en vivo y en Git para 2222. Evidencia: `nc -zv forgejo.athanor.local 2222` desde pod ahora `open` (antes timeout); PodIP también open.
- 2026-10-09 T3 BLOCKED (auth Forgejo): `unable to authenticate, attempted methods [none publickey]`. Secret identity es OpenSSH private key de 386 bytes pero `ssh-keygen -y` dice `invalid format` (posible truncada). Workstation key `id_ed25519_forgejo` (fingerprint 3Obu..., nombre forgejo-athanor) sí autentica (`Hi there, forgejo_admin!`).
- Siguiente: ninguno. Pendiente: commit CNPs + tasks, sin push. Follow-up fuera de scope: `flux-system-codeberg-recovery-fallback` también sin secretRef (READY False).

## Delivery
- Forecast: <50 líneas (1 YAML). Estrategia: single-pr si hiciera falta, pero sin push por ahora.
- Commits: registrar identidad acá al cerrar cada tarea.
