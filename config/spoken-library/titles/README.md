# spoken-library titles — public fixture only

Real specs live outside this repo (private):

`~/sysadmin/data/spoken-library/titles/` — P0/P1 (`title.json` + `cover.jpg`)

Notes stay in `/home/aner/pkm/001 - captura/spoken-library/` (P3/P4, via the bridge).

Point the tools at the private root:

```sh
export SPOKEN_LIBRARY_ROOT="$HOME/sysadmin/data/spoken-library/titles"
mise run audiobookshelf:metadata-enrichment --check --title "$SPOKEN_LIBRARY_ROOT/tao-te-king/title.json"
python3 scripts/spoken-pkm-bridge.py --check --titles-root "$SPOKEN_LIBRARY_ROOT"
```

Without the env var, everything resolves to the synthetic `tao-te-king`
fixture in this directory (offline, no URLs, no hashes, no third-party bytes).
