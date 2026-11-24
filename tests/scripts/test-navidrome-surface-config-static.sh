#!/usr/bin/env bash
# Static contract probe for odd/tasks/navidrome-surface-config.md S1/S2/S4.
# Proves TOML/.nsp shapes, GitOps mounts, and client priority without a cluster.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
B=apps/media/navidrome/base
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

yq -r '.data["navidrome.toml"]' "$B/configmap-navidrome-config.yaml" > "$T/navidrome.toml"
python3 - "$T/navidrome.toml" <<'PY'
import sys, tomllib
d = tomllib.loads(open(sys.argv[1]).read())
assert d["PlaylistsPath"] == "playlists"
assert d["Tags"]["PansofiaPeriod"] == {
    "Aliases": ["PansofiaPeriod"], "MaxLength": 64, "Split": ["; "]
}
assert not [k for k in d if "ignor" in k.lower()]
PY

yq -o=json '.data' "$B/configmap-pansofia-playlists.yaml" > "$T/nsp.json"
python3 - "$T/nsp.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
want = {"name", "comment", "public", "all", "sort"}
bad = {"rules", "conditions", "operator"}
assert sorted(d) == ["baroque.nsp", "classicism.nsp", "romanticism.nsp"]
for raw in d.values():
    o = json.loads(raw)
    assert set(o) == want and not set(o) & bad
    assert o["public"] is True and isinstance(o["all"], list) and o["all"] and o["sort"]
    def walk(x):
        if isinstance(x, dict):
            assert not set(x) & bad
            for v in x.values(): walk(v)
        elif isinstance(x, list):
            for v in x: walk(v)
    walk(o)
PY

kustomize build apps/media/navidrome/base > "$T/render.yaml"
yq -o=json 'select(.kind=="HelmRelease") | {"env": .spec.values.controllers.navidrome.containers.navidrome.env, "config": .spec.values.persistence.config, "persistence": .spec.values.persistence}' "$T/render.yaml" | jq -s '.[0]' > "$T/hr.json"
python3 - "$T/hr.json" <<'PY'
import json, sys
h = json.load(open(sys.argv[1]))
env = {e["name"]: e["value"] for e in h["env"] if "value" in e}
assert env["ND_CONFIGFILE"] == "/etc/navidrome/navidrome.toml"
c = h["config"]["globalMounts"][0]
assert (c["path"], c["subPath"], c["readOnly"]) == ("/etc/navidrome/navidrome.toml", "navidrome.toml", True)
persistence = h["persistence"]
assert "pansofia-playlists" not in persistence
mounts = [m for v in persistence.values() for m in v.get("globalMounts", [])]
assert not any(m.get("path") == "/music/playlists" for m in mounts)
PY

grep -q 'Feishin primary' "$B/README.md"
grep -q 'Supersonic fallback' "$B/README.md"
grep -q 'Feishin primary' docs/guides/music-player-intent.md
grep -q 'Supersonic fallback' docs/guides/music-player-intent.md
! grep -q 'Psysonic' docs/guides/music-player-intent.md
printf 'PASS: navidrome surface config static contract\n'
