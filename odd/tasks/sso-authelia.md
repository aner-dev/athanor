# SSO Authelia — single verification for all homelab UIs

Status: Active. Base: `forgejo/main`. Worktree: `~/workspaces/homelab.feat-sso-authelia`.
Objective: one login covers every homelab UI; arr-wave UIs land SSO-native; break-glass tested.

## Specs

- S1 (ideal): "abrir mi homelab, pasar 1 solo step de 'verification' y tener acceso a TODAS mis UI despues de eso" — "grafana, forgejo, prowlarr, etc etc".
- S2 (fallback): "si authelia esta down, simplemente voy a keepassxc a fetchear 'grafana UI credentials' entry por el payload y listo, y lo mismo con todos los otros payloads. E incluso openbao es otra opcion." → per-app creds stay configured AND reachable without the proxy; revert path tested.
- S3 (model): "OIDC se integra facil si es ROI" → hybrid: OIDC native where the app speaks it (Grafana, Forgejo), forward-auth at the edge for the rest (*arr, qbit); one uniform policy at the proxy, never two systems.
- S4 (mechanism): Cilium 1.20.4 `ExternalAuth` HTTPRoute filter → Authelia `/api/authz/ext-authz` (`implementation: ExtAuthz`, headers Remote-User/Groups/Name/Email). Per route+rule scope — no gateway-level policy object exists in 1.20.
- S5 (failure): fail-closed is spec-mandated, no failOpen knob; break-glass is route-scoped GitOps revert, never gateway-scoped (external gateway is internet-visible via Cloudflare tunnel).
- S6 (sequencing): "quizas es mejor hacerlo ahora que antes del siguiente 70% workload del arr stack" → SSO pilot merges BEFORE arr UIs; arr UI tasks bind to SSO instead of inventing auth. Lanes may run parallel (disjoint surfaces); merge order is what sequences.
- S7 (scope): "es mejor empezar un ODD thorough definitivo de su deployment" → ADR + conventions + skills included (T1, T7), no pilot-only shortcut.

## Tasks

- [ ] T1 — ADR auth architecture (S1,S3,S5,S6): engine choice (Authelia vs alternatives), hybrid model, break-glass design, rollout order. Route: delegated scout → coordinator synthesizes. Checks: ADR lifecycle (053/055), INDEX atomic update.
- [ ] T2 — Authelia deployment (S4): chart decision per ADR-113 (vendor chart wins), namespace + labels, config (users store, session secret, storage for sessions), backup lane, resource sizing. Route: delegated writer (2+ files). Checks: kustomize build, kubeconform, k3d apply, backup job fires.
- [ ] T3 — Gateway wiring pattern (S4,S5): ExternalAuth filter template + ReferenceGrant (mold: linkding), Authelia Namespace CNP (admit reserved:ingress), Envoy egress port lane (9091 NOT allowed today — pick allowed port or extend lane with reason), per-route scope documented. Route: delegated writer. Checks: k3d + Gateway API status (Accepted/Programmed), 200/302/401/403 matrix.
- [ ] T4 — Pilot routes (S1,S6): bind 1–2 low-risk UIs (linkding + prowlarr when landed) to SSO; app-level auth stays as fallback. Route: delegated writer. Checks: single-login session across both UIs; fallback login works with proxy bypassed.
- [ ] T5 — Break-glass runbook + test (S2,S5): revert-one-filter drill on a pilot route (time it), emergency access paths (internal gateway LAN, port-forward), KeePassXC/OpenBao entries verified reachable. Route: inline (runbook) + live drill with human. Checks: drill recorded with timings; no gateway-scoped change.
- [ ] T6 — Rollout remaining UIs (S1,S3): bind prog wave (~13 existing + arr), OIDC-native apps keep proxy policy uniform. Route: stacked slices per app or small batches. Checks: per-route 200/302 matrix; zero NEW gate failures.
- [ ] T7 — Conventions + skills (S7): UI-auth decision recorded (workload-decision-review), SSO operator skill or section, vocabulary terms if coined. Route: inline docs. Checks: rg new terms; skill loads.
- [ ] T8 — Gate evidence per task: L2 render + L3 schema green on every slice; check-base-integrity + check-adr where touched; fresh-session review before each merge (house rule).

## Log

- L1 (2026-11-11, user verbatim): "es decir, el 'ideal scenario' seria abrir mi homelab, pasar 1 solo step de 'verification' y tener acceso a TODAS mis UI despues de eso. grafana, forgejo, prowlarr, etc etc. Eso seria un MONTON de ahorro en tiempo y cognitive load == + dinero. es correcto esto? dame feedback" → verdict: correct direction; SSO before arr-70% (S6).
- L2 (user verbatim): "si, pero no veo la necesidad de un 'piloto authelia', es mejor empezar un ODD thorough definitivo de su deplyoment en otro worktree, asi que ejecuta todo lo necesario antes de eso" → no pilot-only; gateway check executed as prerequisite (mem obs `sso-authelia-gateway-check`): CAPABLE ×5 — Cilium 1.20.4, ExternalAuth present, Authelia ext-authz documented, fail-closed no-knob, break-glass via GitOps revert, tailnet NOT a fallback (zero nodes enrolled).
- L3: worktree `feat/sso-authelia` created on `forgejo/main@35ff18f0`; this doc is commit #1. Delegation: full coordinator + parallel scouts when a task spans 3+ areas (T1–T4, T6); coordinator writes zero edits before scouts return file:line evidence.
