# Convention: runtime settings as code

**Status:** confirmed 2026-11-15. **Scope:** any application setting that lives in the app's own
database or config file — quality profiles, custom formats, libraries, download-client wiring,
indexer entries — as opposed to anything Flux renders.

## The problem this solves

A manifest can declare an app's *shape* (image, volumes, policy, secret references) and still leave
the app **useless**, because what it actually does is decided by settings it stores itself. Those
settings then live nowhere: they are click-ops, unversioned, unreviewable, and lost when the PVC is
recreated. The two failure modes seen here are opposite and both real: settings that nobody can
reproduce after a rebuild, and settings that *look* reproduced because a document describes them.

## The pattern

1. **A declarative spec file, in the repo, as DATA.** Not a manifest, not a ConfigMap, not prose.
   `apps/media/radarr/profiles/hd-bluray-web.spec.json` is the model: thresholds, the quality ladder,
   and one score per custom format.
2. **Vendored upstream data is byte-identical and carries provenance.** If a setting comes from an
   upstream project (TRaSH Guides, a dump, a template), vendor the file **unmodified** and record in
   a `PROVENANCE.md` beside it: source URL and commit, retrieval date, `sha256`, and every value the
   upstream assigns that we depend on. Never retype upstream numbers into our own spec — that is how
   a copy silently diverges from its source.
3. **An idempotent apply script, with an offline dry run.** `mise run radarr:profiles` upserts by
   name, resolves ids at apply time, compares before writing, and never deletes. `--dry-run` prints
   the plan and the exact payloads **without opening a socket**; the only network call lives behind a
   function the dry-run path never reaches.
4. **Verify by effect, in layers, then verify idempotence.** Reach the API's own status endpoint;
   apply; read the settings back through the public interface (not the app's DB); and run a **second**
   time, which must report `0 created / 0 updated / N unchanged`. A script that cannot be run twice
   is not declarative.
5. **The spec is the review surface.** Scores, cutoffs and ladders are reviewed as a diff, the same
   way a manifest is. A setting that only exists in a UI has no reviewer.

## Two traps that cost a day

- **A data file under `apps/` must be JSON, not YAML.** `scripts/validate-yaml.sh` schema-checks
  every `*.yaml` under `apps/` as a Kubernetes manifest, so a data file there produces spurious
  "missing apiVersion/kind/metadata" findings. Widening a shared validator's prune list to
  accommodate one data file is the wrong trade: rename the data. Record the reason *inside* the file
  (`_why_json`) so nobody converts it back.
- **The upstream export is not the API's shape.** TRaSH publishes `specifications[].fields` as an
  object; Radarr's v3 API takes an array of `{name, value}`, and the UI importer performs that
  translation silently. `HTTP 400` on `$.specifications[0].fields` is the signature. A mock that you
  wrote yourself will not catch this — only the real endpoint does, which is why the apply script is
  exercised against a port-forward before it is believed.

## Anti-patterns

- **Click-ops as the source of truth.** A screenshot in a guide is documentation of an intent, never
  the intent itself.
- **Fetching templates at apply time.** It makes the apply depend on egress, and under an egress
  defect it fails in a way that looks like a permissions problem.
- **Vendoring without provenance.** An unhashed copy cannot be diffed against its upstream, so its
  staleness is invisible.
- **Silent rotation.** Any script that regenerates a value it finds already present is a time bomb for
  every consumer that does not restart on its own.

## Games launcher schema instance (T4)

The PC-launch manifest is another instance of this pattern, not a separate registry. Its synthetic schema lives in `docs/guides/pc-launch-manifest.md`: `igdb_id`, `steam_appid`, launcher (`Steam`/`Heroic`/`umu`), executable path, `compatdata` prefix, an env allowlist (`PROTON_ENABLE_WAYLAND` opt-in, `SDL_GAMECONTROLLERCONFIG`) and a `save_profile` reference. The applier supports dry-run, `--check` drift detection and readback; values not measured on the host stay marked synthetic and never become a real title admission. PC builds do not use DAT identity.

## Verification commands (the mold)

```sh
mise run radarr:profiles --dry-run                 # payload shape, zero sockets
mise run radarr:profiles --base-url http://127.0.0.1:7878   # real apply, idempotent
curl -s -H "X-Api-Key: $KEY" $B/api/v3/qualityprofile       # read back what the app believes
```

## References

- `docs/guides/radarr-library-procedure.md` — the operating procedure this convention was extracted from.
- `apps/media/radarr/profiles/PROVENANCE.md` — the provenance table.
- `docs/conventions/external-secrets-contract.md` — the same "declared form, material elsewhere" split, for secrets.
