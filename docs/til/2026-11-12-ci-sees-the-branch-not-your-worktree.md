# CI no ve tu worktree: ve el branch pusheado

## Contexto

2026-11-12, PR #397 (qui). El gate L2 `validate-secrets-contract.sh` fallaba
en CI con `ERROR unknown-manifest: qbittorrent/qui-secrets`, mientras en local
daba 0 errores. La entrada del contract (`k8s/qbittorrent/qui`,
`session_secret`) estaba aplicada en el worktree — `git status` mostraba
`M secrets/contract.yaml` — pero nunca se había commiteado: `git diff
--name-only forgejo/main..HEAD` no listaba el archivo. El push sube commits,
no el worktree.

## La sorpresa

No había nada roto en los manifiestos: había **dos árboles distintos**, el
local (verde) y el de CI (rojo). El diagnóstico que lo prueba sin adivinar es
reproducir CI en un worktree descartable sobre HEAD, sin el cambio local:

```sh
TW=$(mktemp -d) && git worktree add --detach "$TW/qui-ci" HEAD
cd "$TW/qui-ci" && export ATHANOR_CI_GATE=1
mise exec -- bash scripts/validate-secrets-contract.sh
# ==> ERROR unknown-manifest: qbittorrent/qui-secrets ... FAIL
git worktree remove "$TW/qui-ci"
```

El mismo script, el mismo HEAD, el fallo de CI. La regla de convivencia:
**un gate que pasa en local y falla en CI con el mismo comando es, hasta
probar lo contrario, contenido sin commitear** — no flake, no runner.

## Qué hacer la próxima vez

1. Ante "verde acá, rojo allá", comparar árboles antes que logs:
   `git status --porcelain` (¿hay `M` sin commitear?) y
   `git diff --name-only forgejo/main..HEAD` (¿el fix viaja en el push?).
2. Reproducir CI con un worktree detached en `HEAD`: es barato, no toca nada y
   elimina la variable "mi worktree".
3. La entrada del contract y el ExternalSecret que la consume viajan juntos en
   el mismo PR por diseño (T3): si una de las dos mitades queda sin commitear,
   el gate que las cruza es el que cae.
