#!/usr/bin/env bash
# tests/scripts/test-factura-e.sh — fixtures-only tests for scripts/factura-e.sh.
# All fixtures live in a mktemp -d; no repo writes, no ARCA, no credentials.
set -euo pipefail

SCRIPT="scripts/factura-e.sh"
PASS=0
FAIL=0
LAST_OUT=""

ok()  { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

REPO="$(pwd)"
if [ ! -f "$REPO/$SCRIPT" ]; then
  bad "script missing at $SCRIPT"
  echo "RESULT: $FAIL failed, $PASS passed"
  exit 1
fi

FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT

run_cli() { # $1 = description, $2 = expected exit, rest = CLI args
  local desc="$1" want="$2" got=0
  shift 2
  LAST_OUT="$(bash "$REPO/$SCRIPT" "$@" 2>&1)" || got=$?
  if [ "$got" -eq "$want" ]; then
    ok "$desc (exit $got)"
  else
    bad "$desc (want exit $want, got $got)"
  fi
}

expect_line() { # $1 = output, $2 = exact line, $3 = description
  if printf '%s\n' "$1" | grep -qFx -- "$2"; then ok "$3"; else bad "$3 (missing: $2)"; fi
}

expect_no_line() { # $1 = output, $2 = exact line, $3 = description
  if printf '%s\n' "$1" | grep -qFx -- "$2"; then bad "$3 (unexpected: $2)"; else ok "$3"; fi
}

expect_no_text() { # $1 = output, $2 = forbidden substring, $3 = description
  if printf '%s\n' "$1" | grep -qF -- "$2"; then bad "$3 (value leaked)"; else ok "$3"; fi
}

BASE="$FIX/valid.json"
cat > "$BASE" <<'JSON'
{
  "cbte_tipo": 19,
  "tipo_expo": 2,
  "fecha_cbte": "20261122",
  "fecha_pago": "20261121",
  "punto_vta": 4242,
  "punto_vta_fee_ws": true,
  "moneda_id": "USD",
  "moneda_ctz": 1350.50,
  "importe_total": 12345.67,
  "cliente_id_impositivo": "SYNTH-CLIENT-0001"
}
JSON

# --- T3: valid draft, no values in output ---
run_cli "valid draft is ready" 0 draft --draft "$BASE"
for field in cbte_tipo tipo_expo fecha_pago fecha_cbte punto_vta punto_vta_fee_ws moneda_id moneda_ctz importe_total cliente_id_impositivo; do
  expect_line "$LAST_OUT" "$field: OK" "valid draft reports $field OK"
done
expect_line "$LAST_OUT" "READY" "valid draft ends READY"
expect_no_line "$LAST_OUT" "NOT READY" "valid draft has no NOT READY"
for sentinel in SYNTH-CLIENT-0001 12345.67 4242 20261122 20261121 1350.50 USD; do
  expect_no_text "$LAST_OUT" "$sentinel" "draft output hides $sentinel"
done

# --- T3: each manual rule has its own field verdict and exit 1 ---
sed -e '/"fecha_pago"/d' "$BASE" > "$FIX/no-pago.json"
run_cli "missing fecha_pago rejected" 1 draft --draft "$FIX/no-pago.json"
expect_line "$LAST_OUT" "fecha_pago: MISSING" "missing fecha_pago named"
expect_line "$LAST_OUT" "NOT READY" "missing fecha_pago ends NOT READY"

sed -e 's/"cbte_tipo": 19/"cbte_tipo": 20/' "$BASE" > "$FIX/bad-tipo.json"
run_cli "wrong cbte_tipo rejected" 1 draft --draft "$FIX/bad-tipo.json"
expect_line "$LAST_OUT" "cbte_tipo: INVALID" "wrong cbte_tipo named"

sed -e 's/"tipo_expo": 2/"tipo_expo": 3/' "$BASE" > "$FIX/bad-expo.json"
run_cli "wrong tipo_expo rejected" 1 draft --draft "$FIX/bad-expo.json"
expect_line "$LAST_OUT" "tipo_expo: INVALID" "wrong tipo_expo named"

sed -e 's/"fecha_pago": "20261121"/"fecha_pago": "20260230"/' "$BASE" > "$FIX/impossible-date.json"
run_cli "impossible fecha_pago rejected" 1 draft --draft "$FIX/impossible-date.json"
expect_line "$LAST_OUT" "fecha_pago: INVALID" "impossible date named"

sed -e 's/"fecha_pago": "20261121"/"fecha_pago": "21-11-2026"/' "$BASE" > "$FIX/bad-format.json"
run_cli "malformed fecha_pago rejected" 1 draft --draft "$FIX/bad-format.json"
expect_line "$LAST_OUT" "fecha_pago: INVALID" "malformed date named"

sed -e '/"fecha_cbte"/d' "$BASE" > "$FIX/no-cbte.json"
run_cli "missing fecha_cbte rejected" 1 draft --draft "$FIX/no-cbte.json"
expect_line "$LAST_OUT" "fecha_cbte: MISSING" "missing fecha_cbte named"

sed -e 's/"importe_total": 12345.67/"importe_total": 0/' "$BASE" > "$FIX/zero-amount.json"
run_cli "zero importe_total rejected" 1 draft --draft "$FIX/zero-amount.json"
expect_line "$LAST_OUT" "importe_total: INVALID" "zero amount named"

sed -e 's/"importe_total": 12345.67/"importe_total": -1/' "$BASE" > "$FIX/negative-amount.json"
run_cli "negative importe_total rejected" 1 draft --draft "$FIX/negative-amount.json"
expect_line "$LAST_OUT" "importe_total: INVALID" "negative amount named"

sed -e 's/"punto_vta": 4242/"punto_vta": "SYNTH-NONNUMERIC"/' "$BASE" > "$FIX/bad-pv.json"
run_cli "non-numeric punto_vta rejected" 1 draft --draft "$FIX/bad-pv.json"
expect_line "$LAST_OUT" "punto_vta: INVALID" "non-numeric punto_vta named"

sed -e 's/"punto_vta_fee_ws": true/"punto_vta_fee_ws": false/' "$BASE" > "$FIX/no-fee.json"
run_cli "non-FEEWS punto_vta rejected" 1 draft --draft "$FIX/no-fee.json"
expect_line "$LAST_OUT" "punto_vta_fee_ws: INVALID" "FEEWS marker named"

sed -e '/"moneda_id"/d' "$BASE" > "$FIX/no-moneda.json"
run_cli "missing moneda_id rejected" 1 draft --draft "$FIX/no-moneda.json"
expect_line "$LAST_OUT" "moneda_id: MISSING" "missing moneda_id named"

sed -e 's/"moneda_ctz": 1350.50/"moneda_ctz": 0/' "$BASE" > "$FIX/zero-ctz.json"
run_cli "non-positive moneda_ctz rejected" 1 draft --draft "$FIX/zero-ctz.json"
expect_line "$LAST_OUT" "moneda_ctz: INVALID" "non-positive quote named"

sed -e '/"cliente_id_impositivo"/d' "$BASE" > "$FIX/no-cliente.json"
run_cli "missing cliente_id_impositivo rejected" 1 draft --draft "$FIX/no-cliente.json"
expect_line "$LAST_OUT" "cliente_id_impositivo: MISSING" "missing cliente named"

# --- T3: usage and IO errors are 2 and never leak a value ---
run_cli "help succeeds" 0 --help
run_cli "no subcommand is usage error" 2
run_cli "unknown subcommand is usage error" 2 frobnicate
run_cli "missing --draft is usage error" 2 draft
run_cli "missing draft file is IO error" 2 draft --draft "$FIX/absent.json"
run_cli "in-repo draft is IO error" 2 draft --draft "$REPO/AGENTS.md"
expect_no_text "$LAST_OUT" "$REPO" "usage error hides paths"

# --- ADR-144 boundary: emission, signing and submission are refused offline ---
for verb in emit submit authorize FEXAuthorize wsfex wsaa sign homologation; do
  run_cli "$verb refused" 2 "$verb"
  expect_line "$LAST_OUT" "ERROR: fiscal emission is human-owned (ADR-144); agent paths are draft and archive only" "$verb refusal states ADR-144 boundary"
  expect_no_text "$LAST_OUT" "READY" "$verb refusal produces no ready draft"
done
run_cli "help states the emission boundary" 0 --help
expect_line "$LAST_OUT" "Emission, signing and submission are refused (ADR-144)." "help documents ADR-144 refusal"

# --- T5: archive layout, CSV, hash, sidecar mode, no values ---
PDF="$FIX/invoice.pdf"
CAE="$FIX/cae.txt"
printf 'synthetic pdf bytes\nSYNTH-PDF-0001\n' > "$PDF"
printf '%s\n' 'SYNTH-CAE-998877' > "$CAE"
VAULT="$FIX/vault"
run_cli "archive creates canonical layout" 0 archive \
  --pdf "$PDF" --cae-file "$CAE" --vault "$VAULT" \
  --tipo servicios --origen synthco --fecha 20261122
expect_no_text "$LAST_OUT" 'SYNTH-CAE-998877' "archive output hides CAE"

DEST="$VAULT/facturas/2026-11/2026-11-22-servicios-synthco-1.pdf"
if [ -f "$DEST" ]; then ok "archive created $DEST"; else bad "archive missing $DEST"; fi
if cmp -s -- "$PDF" "$DEST"; then ok "archived PDF matches source"; else bad "archived PDF differs"; fi

INDEX="$VAULT/facturas/index.csv"
if [ -f "$INDEX" ]; then ok "archive created index.csv"; else bad "archive missing index.csv"; fi
HEADER="$(head -n 1 "$INDEX" 2>/dev/null || true)"
if [ "$HEADER" = 'fecha,tipo,origen,archivo,sha256,notas' ]; then
  ok "index.csv header is exact"
else
  bad "index.csv header wrong: $HEADER"
fi

COUNT="$(grep -c . "$INDEX" 2>/dev/null || true)"
if [ "$COUNT" -eq 2 ]; then ok "index.csv has exactly one row"; else bad "index.csv rows: $COUNT"; fi
ROW="$(tail -n 1 "$INDEX" 2>/dev/null || true)"
IFS=',' read -r r_fecha r_tipo r_origen r_archivo r_sha r_notas <<< "$ROW"
if [ "$r_fecha" = '20261122' ] && [ "$r_tipo" = 'servicios' ] && [ "$r_origen" = 'synthco' ]; then
  ok "index row carries fecha,tipo,origen"
else
  bad "index row identity wrong: $r_fecha|$r_tipo|$r_origen"
fi
if [ "$r_archivo" = 'facturas/2026-11/2026-11-22-servicios-synthco-1.pdf' ]; then
  ok "index row carries canonical archivo"
else
  bad "index row archivo wrong: $r_archivo"
fi
EXPECTED_HASH="$(sha256sum "$PDF" | awk '{print $1}')"
if [ "$r_sha" = "$EXPECTED_HASH" ]; then ok "index row sha256 matches PDF"; else bad "index row sha256 wrong"; fi
if [ -z "$r_notas" ]; then ok "index row notas empty"; else bad "index row notas not empty"; fi

SIDE="$DEST.cae"
if [ -f "$SIDE" ]; then ok "CAE sidecar created"; else bad "CAE sidecar missing"; fi
if cmp -s -- "$CAE" "$SIDE"; then ok "CAE sidecar matches source"; else bad "CAE sidecar differs"; fi
MODE="$(stat -c '%a' "$SIDE" 2>/dev/null || true)"
if [ "$MODE" = '600' ]; then ok "CAE sidecar mode 0600"; else bad "CAE sidecar mode $MODE"; fi

# --- T5: idempotent rerun with the same PDF + CAE ---
run_cli "archive rerun succeeds" 0 archive \
  --pdf "$PDF" --cae-file "$CAE" --vault "$VAULT" \
  --tipo servicios --origen synthco --fecha 20261122
COUNT="$(grep -c . "$INDEX" 2>/dev/null || true)"
if [ "$COUNT" -eq 2 ]; then ok "rerun keeps exactly one index row"; else bad "rerun index rows: $COUNT"; fi
shopt -s nullglob
ARCHIVED=("$VAULT"/facturas/2026-11/*.pdf)
shopt -u nullglob
if [ "${#ARCHIVED[@]}" -eq 1 ]; then ok "rerun keeps exactly one archived PDF"; else bad "rerun PDF count: ${#ARCHIVED[@]}"; fi
if cmp -s -- "$CAE" "$SIDE"; then ok "rerun leaves sidecar intact"; else bad "rerun changed sidecar"; fi

# --- T5: next free integer when a different PDF already owns n=1 ---
VAULT2="$FIX/vault-next"
mkdir -p "$VAULT2/facturas/2026-11"
printf 'different synthetic pdf\n' > "$VAULT2/facturas/2026-11/2026-11-22-servicios-synthco-1.pdf"
run_cli "archive chooses next free n" 0 archive \
  --pdf "$PDF" --cae-file "$CAE" --vault "$VAULT2" \
  --tipo servicios --origen synthco --fecha 20261122
DEST2="$VAULT2/facturas/2026-11/2026-11-22-servicios-synthco-2.pdf"
if [ -f "$DEST2" ]; then ok "archive created $DEST2"; else bad "archive missing $DEST2"; fi
if grep -qF -- 'facturas/2026-11/2026-11-22-servicios-synthco-2.pdf' "$VAULT2/facturas/index.csv"; then
  ok "second archive indexed under n=2"
else
  bad "second archive not indexed under n=2"
fi

# --- T5: refuse a git worktree vault with no facturas/ ignore, with no writes ---
GITREPO="$FIX/gitrepo"
git init -q "$GITREPO"
IN_VAULT="$GITREPO/vault"
run_cli "unignored in-repo vault refused" 2 archive \
  --pdf "$PDF" --cae-file "$CAE" --vault "$IN_VAULT" \
  --tipo servicios --origen synthco --fecha 20261122
if [ ! -e "$IN_VAULT" ]; then ok "refusal wrote no vault"; else bad "refusal created vault"; fi
if [ ! -e "$GITREPO/facturas" ]; then ok "refusal wrote no facturas dir"; else bad "refusal created facturas dir"; fi
if [ ! -e "$GITREPO/vault/facturas/index.csv" ]; then ok "refusal wrote no index.csv"; else bad "refusal created index.csv"; fi

printf 'facturas/\n' > "$GITREPO/.gitignore"
run_cli "ignored in-repo vault allowed" 0 archive \
  --pdf "$PDF" --cae-file "$CAE" --vault "$IN_VAULT" \
  --tipo servicios --origen synthco --fecha 20261122
if [ -f "$IN_VAULT/facturas/2026-11/2026-11-22-servicios-synthco-1.pdf" ]; then
  ok "ignored vault archived the PDF"
else
  bad "ignored vault did not archive the PDF"
fi

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
