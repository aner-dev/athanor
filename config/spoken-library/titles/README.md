# spoken-library titles — public fixture only

Real specs live outside this repo (private sysadmin checkout,
`upstream:sysadmin/data/spoken-library/titles/` — P0/P1 `title.json` + `cover.jpg`).

Notes stay in the private vault (`001 - captura/spoken-library/`, P3/P4 via the bridge).

Point the tools at the private root:

```sh
export SPOKEN_LIBRARY_ROOT="<sysadmin-checkout>/data/spoken-library/titles"
mise run audiobookshelf:metadata-enrichment --check
python3 scripts/spoken-pkm-bridge.py --check
```

Without the env var, everything resolves to the synthetic `tao-te-king`
fixture in this directory (offline, no URLs, no hashes, no third-party bytes).

The synthetic fixture is NOT applicable: `abs-metadata-enrich.py --apply`
refuses it fail-closed. Never retarget its title/paths at a live item.
