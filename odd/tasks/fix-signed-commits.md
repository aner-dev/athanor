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
- [ ] T4 — BLOQUEADO (red Forgejo): activar `require_signed_commits` en `main` de athanor en Forgejo + instance signing para merges del servidor + verificar con PR real. Route: inline (operación Forgejo autorizada en S5). Espera: HTTPS `forgejo.athanor.local:443` responde `000000`/timeout (2 intentos, `doctor` + API 503 previo); solo SSH `:2222` vive. Reintentar cuando la red al forge vuelva.

## Log

- L1 (origen, verbatim): "todos los PR tienen que ir TODOS firmados con mi gpg sign y/o la signature profesional que usan los devs en entornos profesionales. Esta ese setup + harness AGENTS.md/skills hecho? analizá eso. la IA la manejo yo, y me hago responsable de sus changes, asi quiero esa cofnig tanto param athanor y todos los repos de forgejo como para los futuros repos de trabajos devops"
- L2 (pregunta harness, verbatim): "pero, es normal meter git verify-commit para signatures y firmas? no es over-engineering un CI job para eso? o es actually a standard practice of prod professional envs ? o ninguna? y lo mas importante, tenes toda la informacion para implementar un ODD fix? nunca cambios en main."
- L3 (decisiones, verbatim): "1: si, ambos. 2: Lo primero, athanor solo. 3: si, te autorizo. 4: estas seguro que no hay que explorar nada mas para conseguir mas info? si estas listo, crea el worktree y odd"
- L4: corrección de diseño — job CI con `git verify-commit` descartado como anti-patrón (shallow clones, rango frágil, bug Forgejo #8747 con merges del servidor, bots sin identidad). Enforcement = branch protection `require_signed_commits` + instance signing + firma local. Evidencia: docs Forgejo/Gitea `require_signed_commits`, GitHub "Require signed commits", Equinor AppSec.
- L5: worktree creado `~/workspaces/homelab.fix-signed-commits`, rama `fix/signed-commits` desde `forgejo/main` (e8061e26). Principal queda en `main`, sin cambios.
- L6 (T1 corrección importante): la firma local NO está rota. En el worktree (base `forgejo/main` al día) los commits dan `G Good signature from "Aner <dev-aner@proton.me>"` con key `C47EC0252C86EA98`. Los `N` del análisis previo venían del checkout principal, cuyo `main` local está divergido (ahead 1835 / behind 2089) y mira historia vieja sin firma. `signingkey=DAD01E22...` apunta a la subkey `[E]`, pero gpg resuelve igual a la primaria `[SC]` al firmar — funciona por fallback, aunque la config es engañosa y hay que corregirla a la primaria. Merge-commits del servidor (e8061e26) sí son `N`: Forgejo no firma merges (sin instance signing).
- L7 (T1 bloqueador Forgejo API): `gt-forgejo doctor` → `:443 000000`, instance timeout; `GET /api/v1/user/repos` → 503 antes. Solo SSH (`:2222`, fetch OK) responde. Sin API no se puede verificar pubkey de `forgejo_admin` ni protección de rama. Reintentará en T4; si persiste, va como bloqueador con evidencia.
- L8: commit 1 `37ce78d0` (feature doc) `G` + `Signed-off-by` — prueba commit-level de T2 con la primaria.
- L9: commit 2 `9ec9b9ea` (harness: AGENTS.md + pr-standard + template + gt-pr-workflow) `G`. Base integrity PASS contra `forgejo/main` (ancestry + tree-drift). T4 bloqueado por red al forge (evidencia arriba).
