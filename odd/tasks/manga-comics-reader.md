# ODD: manga-comics-reader — Komga RO sobre topología 5

Status: Active — slice `feat/manga-comics-reader`, base `forgejo/main`. DECIDED 2026-11-16: Komga + `comics/`/`manga/` activas.
Scope: solo reader RO + wiring. Enrichment (komf/comictagger) y adquisición (Mylar fork/Suwayomi) son fase 2, fuera de este slice.

## Specs

- S1: `komga, decidido.` — reader Komga, Kavita descartada salvo pedido explícito.
- S2: `perfecto, de acuerdo, documentalo en el arr stack standard y/o crea un 'arr-stack-topology.md' reference.` — taxonomía `{movies,tv,music,comics,manga}` activas, reservados `anime/books/audiobooks`, SSOT `docs/guides/arr-stack-topology.md` + L0 en standards.
- S3: toolkit fixed para reader/taxonomía/cliente referencia (Komelia documentado, Mihon/Neko BYOD, resto no).
- S4: slice ejecuta en worktree propio `feat/manga-comics-reader` desde `forgejo/main`, sin tocar el checkout principal ni reusar `feat/navidrome`.

## Tasks

- T1 (S4): abrir worktree `feat/manga-comics-reader` con `wt switch -c feat/manga-comics-reader --base forgejo/main`. Route: infra/worktree.
- T2 (S1,S2): `apps/media/komga/base/` — HelmRelease app-template pinneado + PVC `/config` (`longhorn-strict-local`) + mounts RO `media/comics`+`media/manga` sobre `qbittorrent-data` + CNP molde ntfy + Service/HTTPRoute interna. Route: worker.
- T3 (S1,S2): `apps/media/komga/production/` + entrada layer-05 en `apps/media/production/kustomization.yaml` + RecurringJob grupo `komga`. Route: worker.
- T4 (S1,S2): validación pre-merge del lane (kustomize build + kubeconform si disponible, `cilium-dbg preflight validate-cnp`, SOPS decrypt check, `check-base-integrity.sh --base forgejo/main --all`). Route: worker, read-only cluster salvo k3d lane autorizado.
- T5 (S2,S3): docs — research `docs/research/manga-comics-lane.md` (veredictos Komga/komf/comictagger/Mylar/Mihon/Neko/Komelia/BookLore) + cliente referencia documentado. Route: worker.

## Log

- L1: usuario 2026-11-16 `1: komga, decidido.` + `documentalo en el arr stack standard y/o crea un 'arr-stack-topology.md' reference` + `queres tirar algun testing para el toolkit?` → topology.md creado + L0 actualizado (sin commit).
- L2: usuario 2026-11-16 `dale, abri el slice y ejecutalo con un sub-agente, pero quiero seguir racionalizando con vos, puede ejecutar el agente en paralelo mientras seguimos hablando?` → ejecución en background, conversación sigue en sesión principal.
- L3: worker mwjp5tvn-4-mij7 completed 2026-11-16 en `~/workspaces/homelab.feat-manga-comics-reader` (branch `feat/manga-comics-reader`, base forgejo/main@4b18ef4, sin commits). T2-T5 authored sin commitear: komga base (gotson/komga:1.30.1 + digest, /config 2Gi, RO subPaths comics+manga, 568:568, HTTPRoute interna komga.athanor.local, sin ExternalAuth/egress) + production wiring + RecurringJob grupo komga + `docs/research/manga-comics-lane.md`. Gates GREEN: kustomize build base+production, validate-kustomize 5/0/0, kubeconform 78/78, values-subset OK, label-taxonomy PASS, secrets-contract PASS, base-integrity PASS (base avanzó 11 commits a 484e652b7 mid-session, sin overlap). Sin correr (requieren lane k3d + auth): cilium-dbg preflight validate-cnp, SOPS decrypt stage, testing-plan/testing-contract (fuera de surfaces del worker). Scratch /tmp/komga-basecheck-ocwGHu removido por parent. Desvío: CNP molde navidrome en vez de ntfy (sin widening world/host de Cilium#49297) — parent decide si revertir.
- L4: usuario 2026-11-16 `no entiendo lo de 'molde navidrome vs ntfy', a que te referis? 2: si movelos. 3: dale, autorizo!` + `dale, confirmo, ejecutá de punta punta, todo` → DECIDED: molde navidrome aceptado (mínimo, sin world/host; spec T2 corregido en standards L0 Red + topology). Docs movidos al slice (topology.md + standards L0 + este task doc; INDEX.md/cve/til quedan en principal). Branch privada (sin upstream) rebaseada a forgejo/main@51baaae59 (18 behind → 0). Lane k3d autorizado para CNP preflight + SOPS + testing pair.
- L5: lane k3d 2026-11-16 (log `/tmp/komga-k3d-lane2.log`, 28min, socket rootful S8). Intento 1 inválido: `up` fail-fast por cgroup delegation (rootless), todo lo de abajo corrió sin cluster → descartado, no es evidencia. Retry: UP_OK, flux-pre 0, cilium-status 0, apply CNP 0, **preflight validate-cnp 0 (GATE GREEN)**, connectivity 27 failed (todos en policies propias de cilium-test-1 + egress a world sin ruta en el lane; los 2 firmados S6 presentes; ninguno toca komga-cnp — INFORMATIONAL), testing:contract INCOMPLETE (4 probes necesitan cluster live), testing:workload INCOMPLETE (no había plan). SOPS N/A: cero archivos cifrados en el slice (`rg sops:` vacío). Cluster eliminado (down 0); par `pilot-document-dms-inst` ajeno intacto. Commits: a067e491e docs SSOT, f7a3765c4 komga base, 86e50d1f9 wiring+research (los 3 `-S -s`, worktree limpio). Plan T0 en `odd/manga-comics-reader/testing-plan.md` (post-exec; F2–F3 fetch + full pendiente) → fase pre-PR INCOMPLETE por diseño (Gateway/DNS/prod son post-merge), no es un rojo del slice.
