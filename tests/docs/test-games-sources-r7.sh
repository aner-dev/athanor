#!/usr/bin/env bash
# Structural regression for the games-sources R7 slice (odd/tasks/games-sources-r7.md).
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
index="$root/docs/research/videogames-sources-index.md"
bytes="$root/docs/research/videogames-pc-integration.md"
task="$root/odd/tasks/arr-stack-videogames.md"
adr="$root/docs/adr/131-longhorn-lifecycle-classes.md"
plan="$root/odd/tasks/games-sources-r7.md"

fail() { printf 'FAIL %s\n' "$1" >&2; exit 1; }

# S2: every URL the operator supplied is traceable to one of the two registries.
urls=(
  'github.com/xlenore/psx-covers'
  'github.com/DiogoDeMendonca/PSX-Capas'
  'duckstationbios.com'
  'archive.org/details/Duckstation-PS1'
  'gbatemp.net/threads/my-ps1-packs-for-dukstation-updated-28-05-2025.668845/'
  'coolrom.com/roms/psx/38514/Crash_Bash.php'
  'vimm.net/vault/PS3'
  'romspedia.com/roms/playstation-3'
  'romsdl.com/es/roms/playstation-3'
  'romsmania.games/playstation-3/'
  'digitalfoundry.net/games/browse?system=ps3'
)
for url in "${urls[@]}"; do
  rg -Fq -- "$url" "$index" "$bytes" || fail "S2 missing URL: $url"
done

# S1: one admitted P1 cover source, with its four R7 letters in the row.
rg -q '^\| \*\*`xlenore/psx-covers`\*\*.*serial.*era `\[\?\] sin verificar`.*viva \(HTTP pública\) \|$' "$index" \
  || fail 'S1 xlenore row missing or incomplete'
rg -Fq '/covers/default/${serial}.jpg' "$index" || fail 'S1 cover template missing'
[ "$(awk '/^## 1\./{s=1;next} /^## /{s=0} s && /^\|/ && $0 !~ /^\|---/ && $0 !~ /^\| fuente/{n++} END{print n+0}' "$index")" = 26 ] \
  || fail 'S1 registry row count is not 26'
rg -Fq 'Conteo: **26 filas** — 14 `viva`, 5 `degradada`, 7 `rechazada`' "$index" \
  || fail 'S1 registry count line drifted'

# S3: ADR number fixed; the lifecycle conflict is recorded without a live mutation.
! rg -Fq '128-arr-stack-games-leg.md' "$task" || fail 'S3 stale ADR 128 reference'
rg -Fq '129-arr-stack-games-leg.md' "$task" || fail 'S3 ADR 129 reference missing'
rg -Fq '### 6.1 Open conflict' "$adr" || fail 'S3 ADR-131 conflict section missing'
rg -Fq 'pvc-cbd295ff' "$adr" && rg -Fq 'pvc-97b7c072' "$adr" || fail 'S3 RomM PVCs not named'
rg -q '^\| `pvc-cbd295ff`.*\| `renewable` \|' "$adr" || fail 'S3 romm-data census class changed'
rg -q '^\| `pvc-97b7c072`.*\| `renewable` \|' "$adr" || fail 'S3 romm-db census class changed'

# S4: docs, tracker and this test only; no download-plane or storage changes.
if git -C "$root" diff --name-only | rg -v '^(docs/|odd/|tests/)'; then
  fail 'S4 change outside docs/, odd/ or tests/'
fi

# The plan itself must keep the shape check-odd-plan expects.
! rg -Fq 'doce URLs' "$plan" || fail 'plan count did not match the eleven supplied URLs'

printf 'PASS games-sources-r7 structural regression\n'
