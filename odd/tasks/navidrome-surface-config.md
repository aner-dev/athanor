# Feature: Navidrome surface config — períodos SSOT y cliente desktop

Status: Active. Date: 2026-11-24. Scope: servidor Navidrome, ExternalSecret/contract, Feishin/Supersonic config-as-code y docs de cliente. La secuencia PKM/code vive en `~/pkm/odd/tasks/music-surface-phasing`.
Delivery: `ask-on-risk` para cambios de config; sin secretos en Git; sin deploy live sin worktree y gates.

## Specs

S1. "2. T36: tags/períodos + .nsp en Navidrome como SSOT."

S2. "3. T37: config-as-code de Feishin brown-coffee y fallback Supersonic.                                          ▎"

S3. "5. T39: un scrobble real → output listening → tema visible → entrada de diario."

S4. "quise decir 'gruvbox material brown coffe theme' como una idea del approach del team nada más así que volvamos a todo lo de phasing nadie de lo mide más tenemos que empezar el odd de phasing deployment e incluso alguno otro en paralelo?"

Regla derivada de S4: el tema gruvbox material brown coffee es idea de approach, no acceptance criterion. T39 se ejecuta con período y movimiento visibles; el aspecto visual queda como observación opcional.

## Tasks

- [ ] T1 [S1] Declarar `GENRE`/períodos y `PansofiaPeriod` opcional en `navidrome.toml`; verificar que Navidrome indexa custom tags y que `.nsp` smart playlists se reimportan en scan; route `worktree`; commit pendiente.
- [ ] T2 [S2] Generar config-as-code de Feishin (tema file-backed, servidor Navidrome, filtros/covers) y mantener Supersonic como fallback sin secretos en template; route `worktree`; commit pendiente.
- [ ] T3 [S2] Corregir docs stale de cliente: `apps/media/navidrome/base/README.md`, `docs/guides/supersonic-desktop-config.md`, `docs/guides/music-player-intent.md`, `odd/tasks/navidrome.md:53`; route `worktree`; commit pendiente.
- [ ] T4 [S3] Verificación por efecto con un track tagueado: scrobble real, `works`/`movements`, período visible en cliente y fallback Supersonic funcional; route `worktree + live verify`; commit pendiente.

## Log

L1 (pedido original, verbatim): "me equivoqué ese contexto era para otra sesión así que olvídate de eso y volvamos al anterior request de los dos ovd que se dio del phishing a primario
 1. T35: sync del design system y definir si Group Box Material Brown Coffee es starter nuevo.                  ▎
 2. T36: tags/períodos + .nsp en Navidrome como SSOT.
 3. T37: config-as-code de Feishin brown-coffee y fallback Supersonic.                                          ▎
 4. T38: Adapter A leyendo scrobbles + período Pansofia.                                                        ▎ ▾ AGENTS                             1 done
 5. T39: un scrobble real → output listening → tema visible → entrada de diario.

quise decir 'gruvbox material brown coffe theme' como una idea del approach del team nada más así que volvamos a todo lo de phasing nadie de lo mide más tenemos que empezar el odd de phasing deployment e incluso alguno otro en paralelo?"

L2 (2026-11-24, evidencia de cliente): Feishin declara soporte para Navidrome, Jellyfin y OpenSubsonic; temas desktop JSON + CSS file-backed; editor de smart playlists de Navidrome confirmado; server setup sigue siendo UI/store persistido. Supersonic solo paleta/TOML. rmpc es cliente MPD y no aplica sin bridge, queda fuera de este ODD.

L3 (2026-11-24, límite): Navidrome 0.64.2 expone `works`/`movements` por OpenSubsonic desde tags `WORK`, `MUSICBRAINZ_WORKID`, `MOVEMENTNAME`, `MOVEMENT`, `MOVEMENTTOTAL`. Tres FLACs de Musopen ya están tagueados. No se han declarado períodos ni `.nsp`; no hay cambio live ni commit en este turno.

L4 (2026-11-24, work-unit execution in `/home/aner/workspaces/homelab.feat-navidrome-surface-config`, tracker commit 0e5a5d95c): static S1/S2/S4 work only — no commit, no live cluster access, no `kubectl`/apply, no secret values, no contracts/PKM/code touched. Exact files changed: `apps/media/navidrome/base/configmap-navidrome-config.yaml` (new), `apps/media/navidrome/base/configmap-pansofia-playlists.yaml` (new), `apps/media/navidrome/base/helm-release.yaml`, `apps/media/navidrome/base/kustomization.yaml`, `apps/media/navidrome/base/README.md`, `docs/guides/feishin-desktop-config.md` (new), `docs/guides/supersonic-desktop-config.md`, `docs/guides/README.md`, `odd/tasks/navidrome.md`, `odd/tasks/navidrome-surface-config.md` (this entry). Checks run from the lane: `bash scripts/validate-kustomize.sh apps/media/navidrome` → `PASS: 4 | FAIL: 0 | SKIP (empty): 0`, exit 0; `bash scripts/validate-kubeconform.sh apps/media/navidrome` → `Summary: 27 resources found parsing stdin - Valid: 27, Invalid: 0, Errors: 0, Skipped: 0` / `PASS: 4 overlays | SKIP (build): 0 | SKIP (empty): 0`, exit 0; `bash scripts/validate-secrets-contract.sh` → `payload contract gate: PASS` (`67 passed, 0 failed` converge, `51 passed, 0 failed` audit, `32 passed, 0 failed` live audit; `audit: 0 error(s), 0 warning(s)`), exit 0. `kustomize build apps/media/navidrome/base` confirms both ConfigMaps, `ND_CONFIGFILE=/etc/navidrome/navidrome.toml`, and read-only mounts at `/etc/navidrome/navidrome.toml` (subPath) and `/music/playlists`. T4 effect proof (real scrobble, `works`/`movements`, period visible in client, Supersonic fallback used) and reimport-on-scan of the nested `/music/playlists` mount were NOT performed: no live apply was authorized; S3 stays open at that verification step. The gruvbox-material-brown-coffee theme is approach-only, not an acceptance criterion.

L5 (2026-11-24, work units after private rebase): commit `38ada51b8` opens the tracker; commit `eff1ebed6` implements S1/S2/S4 with the ConfigMaps, mounts, Feishin-primary docs and `tests/scripts/test-navidrome-surface-config-static.sh`. Parent re-ran the static probe (`PASS`), kustomize `PASS: 4 | FAIL: 0`, kubeconform `27 valid / 0 invalid` and `validate-secrets-contract PASS`. Independent verifier `Risk: item 3` was PASS after the stale `music-player-intent.md` doc was fixed. Branch was private (no upstream) and was rebased onto `forgejo/main`; no force-push. Live effect verification (T4/S3) remains pending because no branch config was applied to the cluster.

L6 (2026-11-24, post-merge hotfix in `/home/aner/workspaces/homelab.fix-navidrome-playlist-mount`): PR 889 landed the S1 `.nsp` ConfigMap and its `/music/playlists` mount; on the cluster the kubelet failed with `mkdirat /music/playlists: read-only file system` and Navidrome entered `CrashLoopBackOff`. Root cause: a ConfigMap volume nested inside the producer-owned read-only `/music` subPath needs a mountpoint on a `readOnlyRootFilesystem: true` container, which the kubelet cannot create. The live patch removed that mount and pod `navidrome-6c6f8cdd9-f4cmr` is Running; the HelmRelease still records the failed upgrade. This GitOps hotfix removes the `pansofia-playlists` volume/mount, keeps `PlaylistsPath = "playlists"` and the ConfigMap declaration as the declarative source, and changes no credentials or secret references. Live `.nsp` delivery needs a separate safe slice; T4/S3 effect proof remains pending.
