# jellyfin-sso-seed-robust — seed tolerante a 3 formas + fail-closed

Parent track: odd/tasks/jellyfin-sso.md (T2). No duplica ese lane: este slice
cubre solo el seed init (forma stub live + crash del rollout), en rama propia.

Status: Active
Lane: feat/jellyfin-sso-seed-robust

## Specs

- S1: "sigo sin ver el 'sign in with authelia'" — el botón no aparece porque el
  rollout del fix se trabó (seed BackOff → Flux Stalled → rollback al código viejo).
- S2: "arreglalo vos, ahora" — fix en rama propia, sin tocar feat/jellyfin-sso-key.
- S3: el XML live tiene OidConfigs VACÍO sin provider authelia (287 bytes,
  verificado por lectura de estructura sin valores) — el seed viejo lo dejaba
  intacto para siempre y el botón no aparecía nunca.
- S4: el seed nunca más puede trabar un rollout: toda forma desconocida o
  estado transitorio (sin secreto, XML no parseable, error FS) sale 0 con log
  ruidoso; login local intacto.

## Tasks

- T1 (S1,S3): seed tolerante — migrar bare-key (igual que antes), INSERTAR
  provider authelia cuando OidConfigs existe sin él, no tocar cuando ya está.
  Route: implement. Commit: pendiente.
- T2 (S4): OSError/ValueError guard en escrituras; placeholder-count estricto
  solo en el path de template fresco. Route: implement (mismo commit T1).
- T3 (S1-S4): validación offline — 6 fixtures (stub-live exacto, sin secreto,
  legacy, ausente, bueno, no-parseable): todos rc=0, outcomes + parsed keys
  verificados; secreto de prueba nunca logueado. Route: test.
- T4: PR + merge + re-test de browser por el operador. Route: parent.

## Log

- L1 (usuario, verbatim): "sigo sin ver el 'sign in with authelia'" + "arreglalo vos, ahora".
- L2 (evidencia): rollout del fix trabado — RS jellyfin-577d9979d6, init
  seed-sso-plugin BackOff, HelmRelease Stalled/Failed, rollback a
  jellyfin-7b9997d585; gateway 403 por falta de endpoints sanos (firma 49297
  conocida, causa distinta). Pod viejo 1/1 Running, ruta 302 al login viejo.
- L3 (evidencia): estructura live leída sin valores — PluginConfiguration con
  SamlConfigs/, OidConfigs/ VACÍO, EnforceSsoOnly, SsoOnlyExemptUsernames,
  287 bytes, cero menciones a authelia. Tercera forma que el seed no conocía.
