# Fix: commits firmados GPG + Signed-off-by en athanor

## Header

Rama: `fix/signed-commits`. Base: `forgejo/main`. Alcance: solo repo `athanor`.
Política: GPG obligatorio + `Signed-off-by` obligatorio. Autor = humano, sin trailers de IA.

## Specs

- S1: "todos los PR tienen que ir TODOS firmados con mi gpg sign y/o la signature profesional que usan los devs en entornos profesionales."
- S2: "la IA la manejo yo, y me hago responsable de sus changes, asi quiero esa cofnig tanto param athanor y todos los repos de forgejo como para los futuros repos de trabajos devops"
- S3: decisión 1 — "si, ambos." (GPG + Signed-off-by, ambos obligatorios).
- S4: decisión 2 — "Lo primero, athanor solo." (multi-repo y futuros repos devops quedan fuera de este slice).
- S5: decisión 3 — "si, te autorizo." (autorizado a tocar protección de rama en Forgejo y verificar pubkey del usuario `forgejo_admin`).
- S6: "nunca cambios en main." (trabajo en worktree `fix/signed-commits`, PR contra `main`).

## Tasks

- [x] T1 — Evidenciar firma rota + estado Forgejo: `git log --show-signature` en worktree, `signingkey` actual (subkey `[E]` vs primaria `[SC]`), pubkey subida a `forgejo_admin`, protección de rama actual. Route: inline. Commit: no (evidencia en Log). Resultado: firma local FUNCIONA (ver L6); pendiente Forgejo API (ver L7, bloqueador red).
- [x] T2 — Fix local signing: corregir `signingkey` a primaria/C47E o email, `tag.gpgsign=true`, convención `commit -s` siempre. Verificar con commit de prueba que `git log --show-signature` dé `G`. Route: inline (1 archivo config + verificación). Resultado: repo-local `user.signingkey=C47EC0252C86EA98`, `tag.gpgsign=true`; commit 37ce78d0 `G` + `Signed-off-by`. Global intacto (otros repos fuera del slice).
- [x] T3 — Harness: `docs/conventions/pr-standard.md` + `.forgejo/PULL_REQUEST_TEMPLATE.md` + `.agents/skills/tea-pr-workflow/SKILL.md` (+ `AGENTS.md` si corresponde) exigen GPG + `-s`, sin `Co-Authored-By` de IA. Sin GATE de `verify-commit` en CI (anti-patrón; la cripto la hace el forge). Route: inline o writer si toca 2+ archivos no triviales.
- [ ] T4 — Decisión S6 pendiente (ver L10): activar `require_signed_commits` en `main` SOLO con instance signing configurado; sin él, los merge-commits `--no-ff` del servidor (`N`) serían rechazados y se rompe el merge (Forgejo #8747). Requiere acceso admin al servidor (humano). Verificación del slice: PR de este branch por túnel local, merge PROHIBIDO desde esta sesión.

## Log

- L1 (origen, verbatim): "todos los PR tienen que ir TODOS firmados con mi gpg sign y/o la signature profesional que usan los devs en entornos profesionales. Esta ese setup + harness AGENTS.md/skills hecho? analizá eso. la IA la manejo yo, y me hago responsable de sus changes, asi quiero esa cofnig tanto param athanor y todos los repos de forgejo como para los futuros repos de trabajos devops"
- L2 (pregunta harness, verbatim): "pero, es normal meter git verify-commit para signatures y firmas? no es over-engineering un CI job para eso? o es actually a standard practice of prod professional envs ? o ninguna? y lo mas importante, tenes toda la informacion para implementar un ODD fix? nunca cambios en main."
- L3 (decisiones, verbatim): "1: si, ambos. 2: Lo primero, athanor solo. 3: si, te autorizo. 4: estas seguro que no hay que explorar nada mas para conseguir mas info? si estas listo, crea el worktree y odd"
- L4: corrección de diseño — job CI con `git verify-commit` descartado como anti-patrón (shallow clones, rango frágil, bug Forgejo #8747 con merges del servidor, bots sin identidad). Enforcement = branch protection `require_signed_commits` + instance signing + firma local. Evidencia: docs Forgejo/Gitea `require_signed_commits`, GitHub "Require signed commits", Equinor AppSec.
- L5: worktree creado `~/workspaces/homelab.fix-signed-commits`, rama `fix/signed-commits` desde `forgejo/main` (e8061e26). Principal queda en `main`, sin cambios.
- L6 (T1 corrección importante): la firma local NO está rota. En el worktree (base `forgejo/main` al día) los commits dan `G Good signature from "Aner <dev-aner@proton.me>"` con key `C47EC0252C86EA98`. Los `N` del análisis previo venían del checkout principal, cuyo `main` local está divergido (ahead 1835 / behind 2089) y mira historia vieja sin firma. `signingkey=DAD01E22...` apunta a la subkey `[E]`, pero gpg resuelve igual a la primaria `[SC]` al firmar — funciona por fallback, aunque la config es engañosa y hay que corregirla a la primaria. Merge-commits del servidor (e8061e26) sí son `N`: Forgejo no firma merges (sin instance signing).
- L7 (T1 bloqueador Forgejo API): `gt-forgejo doctor` → `:443 000000`, instance timeout; `GET /api/v1/user/repos` → 503 antes. Solo SSH (`:2222`, fetch OK) responde. Sin API no se puede verificar pubkey de `forgejo_admin` ni protección de rama. Reintentará en T4; si persiste, va como bloqueador con evidencia.
- L8: commit plan `539005e5` (feature doc) `G` + `Signed-off-by` — prueba commit-level de T2 con la primaria (SHAs pre-rebase: 37ce78d0).
- L9: commit harness `73eaf3ea` (AGENTS.md + pr-standard + template + gt-pr-workflow) `G` (pre-rebase: 9ec9b9ea). Base integrity PASS contra `forgejo/main` (ancestry + tree-drift). T4 red: ver L10.
- L10: rebase onto `forgejo/main@d6ca1b2b` con `git rebase --gpg-sign`: 3/3 commits re-firmados `G` (C47E), 3/3 `Signed-off-by` intactos, ancestry PASS descendiente directo. Doc-sync `9c848eb5`→rebaseado. Red Forgejo: túnel local `18080` OK (healthz 200, Gitea 17.0.1, cuenta válida); protecciones en main = `[]` (ninguna); pubkey primaria C47E subida y `verified:true`. Decisión pendiente S6: NO activar `require_signed_commits` aún — merge-commits del servidor son `N` y sin instance signing los rompería (Forgejo #8747).
- L11 (sin commitear para no mover el head del PR): push `fix/signed-commits` (4/4 `G`) + PR #296 creado por túnel (`/pulls/296`, mergeable:yes, 13 checks pending — runners con el stall conocido de Envoy). CI manual verde (L1-L4 en body). Label `type:docs` pendiente en UI (`http://127.0.0.1:18080`, token sin scope). Merge PROHIBIDO desde esta sesión.
