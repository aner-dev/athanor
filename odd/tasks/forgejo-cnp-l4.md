# fix/forgejo-cnp-l4 — Forgejo Ready via CNP L7->L4

Status: Active
Lane: live post-merge single-writer (incident fix, no k3d lane — CNP change validates via Flux reconcile + kubelet readiness + endpoints)

## Specs

S1: Forgejo pod `forgejo-forgejo-*` must become Ready (1/1) with kubelet `GET /api/healthz` succeeding consistently.
S2: Endpoints `forgejo-forgejo-http` and `forgejo-forgejo-ssh` must be populated (Gateway + SSH VIP recover).
S3: No change to allowed sources: `ingress`, `world`, `host` on TCP 3000 remain allowed (pure L4, same L3/L4 scope as before).

## Tasks

- [x] T1 (S1-S3): Remove L7 `rules: http: - {}` from rule 3 in `apps/forgejo/base/networking/cnp.yaml`, keep comment updated; commit as work-unit.
- [ ] T2 (S1-S2): Verify via Flux reconcile: pod Ready, endpoints populated, kube-probe logs succeeding.
- [x] T3: Open PR against `forgejo/main` with `type:bug`, record gate results; do NOT merge from execution session. PR #285 `fix(forgejo): drop L7 allow-all on :3000, restore Ready via pure L4` abierto 2026-11-02 vía token-ceremony (port-forward directo al pod + GITEA_TOKEN env, gateway bypasseado). Gates: PENDIENTE pegar `pr checks 285`. Merge: sesión fresca de review, nunca esta.

## Log

L1: User 2026-11-02: "Forgejo esta caido, explorá y fixeá" + later: long-term root cause, document, learn, evaluate networking design change; authorized host debug + cilium-agent restart.
L2: Evidence: pod 0/1, readiness timeout to podIP:3000/api/healthz; BPF CT shows L7 `ProxyRedirect` stuck (Tx 0) for host+ingress, L4 works; Envoy `ingress-cluster` cx_connect_fail; Gateway 503 global (all services); live L4 patch restored 1/1 + endpoints, Flux reverted.

L3: 2026-11-02 push OK: `git push forgejo fix/forgejo-cnp-l4` (SSH via .243 after live L4 patch restored endpoints). Commits: 178d937f (docs plan), b98c0817 (fix CNP). Base integrity PASS vs forgejo/main 058c38e7. L2+L3 scoped validation PASS. PR creation BLOCKED: `gt doctor` HTTPS :443 000000 (gateway 503 global, same incident) — PR to be opened once gateway API recovers; branch is pushed and safe.

L4: 2026-11-02 pre-reboot handoff — live L4 re-applied, pod 1/1, endpoints http+ssh populated, kube-probe 200, SSH VIP .243:2222 OPEN. All 4 commits pushed to `forgejo/fix/forgejo-cnp-l4` (178d937f, b98c0817, bb573cc4, 5fb299f5). PR creation still blocked by gateway HTTPS 503 → open after node reboot via normal `gt pr create`. Flux will revert the live patch within minutes (pod back to 0/1 until PR merges); the durable fix is the pushed branch. Human runs `doas reboot` next.

L5: Post-reboot 2026-11-02 ~14:05Z — reboot fixed Envoy L7 for host (kubelet 200 via L7) and gateway->Grafana (L4, 200). Pod recreated (bc9zl) Ready WITH L7, but gateway->Forgejo still 503: Gateway EDS empty while EndpointSlice read `ready:false` (controller lag + probe flapping), then EDS populated yet Envoy cx_connect_fail persists. BPF map correct (ingress 3000 NONE/L4, verdict allow), pod SYN-ACKs, Envoy never ACKs — systematic reply-path loss specific to Envoy upstream sockets (kubelet same src IP works). Stale ProxyRedirect CT entries (expires ~8k) from L7 era coexist. Live L4 re-applied 14:0xZ: pod stable 1/1, slice ready:true, SSH VIP OPEN, pushes OK (branch fully on remote). Gateway->Forgejo STILL 503 post-L4 (Envoy restart made it worse: new Envoy fails even Grafana). Root needs root-level BPF/iptables/TPROXY tracing or Cilium upgrade (1.20.3 + k3s 1.34 + TCX + external Envoy). Other worktrees: push/SSH unblocked; PR creation waits for gateway.

L6: 2026-11-02 execution pass (direct, no subagents → no jev consult/log pairs): T1 VERIFIED in branch — `git diff forgejo/main...HEAD` shows L7 `rules: http: - {}` removed + Pure-L4 comment, `rg` finds no `rules:` in source, `kubectl kustomize apps/forgejo/base` OK (1030 lines, no L7 in CNP), base-integrity PASS vs 058c38e7 (6 ahead, 0 behind). T2 LIVE-FAIL as predicted post-Flux-revert: pod bc9zl 0/1 (`Readiness probe failed: ... Client.Timeout`), `forgejo-forgejo-http/ssh` Endpoints EMPTY, slices `ready:false/serving:false`, live CNP still HAS L7, Flux at main 058c38e7 (layer-05-apps reconciling). T3 BLOCKED: `gt doctor` instance 503, `gt pr list` 503, `git fetch forgejo` SSH 192.168.100.243:2222 `No route to host` (SSH VIP has no ready endpoints). No commit (tree clean, T1 commit b98c0817 already holds the fix); no push attempted (network down + needs push auth). Next: re-apply live L4 only as incident triage if SSH needed, then open PR once gateway/API recovers, merge PR → Flux reconciles → T2 can go green.

L7: 2026-11-02 triage-B AUTORIZADO por el usuario (no esperar al gateway). `kubectl patch cnp ... remove /spec/ingress/4/toPorts/0/rules` OK — vivo en L4, pod bc9zl 1/1 en el primer poll, `forgejo-forgejo-http/ssh` Endpoints poblados (10.42.52.17:3000/2222), SSH VIP .243:2222 OPEN. Commit docs a8dc02b9 + `git push -u forgejo fix/forgejo-cnp-l4` OK (ca237d45..a8dc02b9). `validate-kustomize` PASS 178/0, `validate-kubeconform` Valid 1624 Invalid 0. PR create BLOCKED igual: `Gitea API 503 for GET /api/v1/orgs/forgejo_admin`. Aislamiento: directo al pod por port-forward `GET /api/v1/version` responde JSON de Forgejo (app sana vía L4); por gateway `upstream connect error ... connection timeout` (Envoy upstream roto, global — grafana también 503). Conclusión: el merge L4 restaura Ready/endpoints/SSH pero el 503 del gateway es datapath Envoy y necesita root-cause aparte (BPF/iptables/TPROXY o upgrade Cilium). Flux revertirá el parche vivo en minutos (vuelta a 0/1 hasta el merge). PR listo para crear en cuanto haya API (humano con su auth por port-forward, o gateway recuperado); NO mergear desde esta sesión.

L8: 2026-11-02 peer `fix/cilium-gateway-upstream` responde: (1) no tocan el vivo, lado cerrado (L9), sin necesidad de ventana; (2) de su rama NO viene fix del gateway — diagnóstico + #49784; el fix es nuestro L4, nuestro PR no les espera; camino = ventana L4 manual + token-ceremony; (3) cruce k3d-pod→pod-L4-OK vs vivo-gateway→pod-KO-con-L4 aísla pierna rota a gateway-Envoy→pod (path ingress, mark 0x80000). Veredicto CNP-independencia con costo cero: la pierna falla con L7 (L5: EDS poblada + cx_connect_fail) y con L4 (triage: endpoints ready, direct-pod 200, gateway timeout) + gateway 503 para grafana (no pasa por nuestra CNP). Lectura actual: Flux ya revirtió a L7, pod 0/1 — revert confirmado. Push d194210f OK pre-revert; commit L8 local, push pendiente de próxima ventana L4.

L9: Peer confirma sumado al #49784 como issuecomment-6584007872 con atribución (secondhand con permiso) y veredicto CNP-independiente; L10 en su doc. Issue con scope preciso: pierna (gateway-)Envoy→pod, no capa de policy. Coordinación cerrada — queda solo nuestro T3 vía token-ceremony.

L10: 2026-11-02 PR #285 CREADO por el humano (token-ceremony single-use `all`, port-forward al pod + env, bypasseando gateway 503). Ventana L4 + push c8037f65 verificados pre-creación. Tokens single-use a borrar (dos minteados, uno quemado en chat). Merge pendiente: sesión fresca + gates verdes.
