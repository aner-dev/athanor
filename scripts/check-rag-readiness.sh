#!/usr/bin/env bash
# check-rag-readiness.sh — report-only watcher: ¿ya paga un RAG (Qdrant+rreank) en el homelab?
#
# WHAT IT WATCHES
#   Tres contadores baratos que deciden si el corpus de texto justifica RAG:
#     1. VOLUME: cantidad de PDFs + MB de texto real (.md + txt extraído).
#        El arr-stack (música/pelis/anime/comics) NO entra: son binarios con
#        índice propio (Lidarr/Radarr/Jellyfin). Solo libros/papers/texto.
#     2. MISS-DIFUSO: veces por mes que FTS/Engram no alcanzó porque no te
#        acordabas las palabras exactas. Es la señal líder — sin misses no hay ROI.
#        Se registra con: check-rag-readiness.sh --miss "lo que buscabas"
#     3. FRECUENCIA: queries difusas/semana (derivada de los miss + uso).
#   Veredictos: NOT-READY (seguir con FTS+Engram) / READY (armar pipeline liviano
#   primero con sqlite-vec, Qdrant después) / plus UNREACHABLE (exit 2).
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation cron
#   contra el checkout long-lived, nunca worktree, nunca in-cluster. Push a ntfy
#   EXTERNO para que sobreviva a un outage del gateway.
#
# Usage:
#   ./scripts/check-rag-readiness.sh            # reporte humano verboso
#   ./scripts/check-rag-readiness.sh --cron     # quiet: solo en transición/error
#   ./scripts/check-rag-readiness.sh --miss "query que FTS no encontró"
#                                               # suma 1 al contador mensual de miss
#   ./scripts/check-rag-readiness.sh --reset-month
#                                               # rota el contador (corre el día 1)
#
# Automation (weekly workstation cron, Monday 11:00 house slot):
#   0 11 * * 1 NTFY_URL=https://ntfy.sh/<long-random-topic> /home/aner/workspaces/homelab/scripts/check-rag-readiness.sh --cron >> /home/aner/.local/state/rag-readiness.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it).
#
# Environment:
#   NTFY_URL                 REQUIRED in --cron mode (external topic URL).
#   PKM_DIR                  corpus root (default $HOME/pkm)
#   RAG_PDF_THRESHOLD        PDFs que justifican evaluar RAG (default 2000)
#   RAG_TEXT_MB_THRESHOLD    MB de texto real que justifican RAG (default 2048)
#   RAG_MISS_THRESHOLD       miss-difusos/mes que justifican RAG (default 20)
#   CHECK_RAG_STATE_FILE     override state file (tests usan temp file)
#   CHECK_RAG_MISS_FILE      override miss-counter file (tests usan temp file)
#
# State files (nunca commiteados, runtime bajo XDG_STATE_HOME):
#   rag-readiness.state  línea 1: veredicto (NOT-READY|READY)
#   rag-miss.count       <YYYY-MM> <count> — un archivo, rota con --reset-month
#
# Exit codes (watcher standard): 0 = check completado (cualquier veredicto);
#   2 = estado indeterminado (PKM inaccesible, NTFY_URL faltante en --cron).

set -euo pipefail

PKM_DIR="${PKM_DIR:-$HOME/pkm}"
PDF_THRESHOLD="${RAG_PDF_THRESHOLD:-2000}"
TEXT_MB_THRESHOLD="${RAG_TEXT_MB_THRESHOLD:-2048}"
MISS_THRESHOLD="${RAG_MISS_THRESHOLD:-20}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${CHECK_RAG_STATE_FILE:-$STATE_DIR/rag-readiness.state}"
MISS_FILE="${CHECK_RAG_MISS_FILE:-$STATE_DIR/rag-miss.count}"
NTFY_URL="${NTFY_URL:-}"

MODE="report"
if [[ "${1:-}" == "--cron" ]]; then MODE="cron"; fi
if [[ "${1:-}" == "--miss" ]]; then MODE="miss"; fi
if [[ "${1:-}" == "--reset-month" ]]; then MODE="reset"; fi

CUR_MONTH="$(date +%Y-%m)"

# --- miss counter helpers ---
read_miss() {
  # echo "<month> <count>" o "none 0"
  if [[ -f "$MISS_FILE" ]]; then
    cat "$MISS_FILE"
  else
    echo "none 0"
  fi
}

if [[ "$MODE" == "miss" ]]; then
  QUERY="${2:-}"
  prev="$(read_miss)"
  prev_month="$(echo "$prev" | awk '{print $1}')"
  prev_count="$(echo "$prev" | awk '{print $2}')"
  [[ "$prev_count" =~ ^[0-9]+$ ]] || prev_count=0
  if [[ "$prev_month" == "$CUR_MONTH" ]]; then
    new_count=$((prev_count + 1))
  else
    new_count=1
  fi
  mkdir -p "$(dirname "$MISS_FILE")"
  printf '%s %s\n' "$CUR_MONTH" "$new_count" > "$MISS_FILE"
  # SC2016 is a false positive here: the single quotes are literal output and
  # $QUERY still expands because the whole string is double-quoted.
  # shellcheck disable=SC2016
  echo "miss registrado: $CUR_MONTH count=$new_count${QUERY:+ query='$QUERY'}"
  echo "tip: cuando FTS te falle >$MISS_THRESHOLD veces/mes durante 2 meses, el watcher pasa a READY."
  exit 0
fi

if [[ "$MODE" == "reset" ]]; then
  mkdir -p "$(dirname "$MISS_FILE")"
  printf '%s 0\n' "$CUR_MONTH" > "$MISS_FILE"
  echo "contador rotado: $CUR_MONTH 0"
  exit 0
fi

CRON=0
if [[ "$MODE" == "cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi

log() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

# --- probe 1: volumen (rápido, sin extraer PDFs en el watcher) ---
if [[ ! -d "$PKM_DIR" ]]; then
  echo "ERROR: PKM_DIR inaccesible: $PKM_DIR"
  exit 2
fi
pdf_count="$(find "$PKM_DIR" -type f \( -iname "*.pdf" \) 2>/dev/null | wc -l | tr -d ' ')"
md_count="$(find "$PKM_DIR" -type f -name "*.md" 2>/dev/null | wc -l | tr -d ' ')"
# Texto real: suma de .md + .txt (extracciones ya hechas). Los PDF sin extraer
# NO cuentan como texto — esa es la trampa que infla el ROI.
text_kb="$(find "$PKM_DIR" -type f \( -name "*.md" -o -name "*.txt" \) -printf '%s\n' 2>/dev/null | awk '{s+=$1} END {print int(s/1024)}')"
text_mb=$((text_kb / 1024))

# --- probe 2: miss-difuso del mes corriente ---
miss_month="none"; miss_count=0
if [[ -f "$MISS_FILE" ]]; then
  miss_month="$(awk '{print $1}' "$MISS_FILE")"
  miss_count="$(awk '{print $2}' "$MISS_FILE")"
  [[ "$miss_count" =~ ^[0-9]+$ ]] || miss_count=0
  if [[ "$miss_month" != "$CUR_MONTH" ]]; then
    miss_count=0  # mes viejo sin rotar: no arrastra al mes actual
  fi
fi

# --- veredicto (las 3 condiciones juntas, no una sola) ---
state="NOT-READY"
reasons=()
if [[ "$pdf_count" -ge "$PDF_THRESHOLD" ]]; then reasons+=("pdfs=$pdf_count>=${PDF_THRESHOLD}"); fi
if [[ "$text_mb" -ge "$TEXT_MB_THRESHOLD" ]]; then reasons+=("texto=${text_mb}MB>=${TEXT_MB_THRESHOLD}MB"); fi
if [[ "$miss_count" -ge "$MISS_THRESHOLD" ]]; then reasons+=("miss=${miss_count}>=${MISS_THRESHOLD}/mes"); fi

if [[ "${#reasons[@]}" -ge 2 ]]; then
  # 2 de 3 alcanzan: volumen + dolor comprobado. 1 sola no justifica Qdrant.
  state="READY"
fi
detail="pdfs=$pdf_count md=$md_count texto=${text_mb}MB miss_mes=$miss_count(${CUR_MONTH}) umbrales=[${PDF_THRESHOLD}pdfs,${TEXT_MB_THRESHOLD}MB,${MISS_THRESHOLD}miss]"

log "rag-readiness: $state — $detail"
if [[ "$state" == "READY" ]]; then
  log "gatillos: ${reasons[*]}"
  log "next: pipeline liviano primero (docling -> .md + sqlite-vec + rerank on-demand). Qdrant en k8s solo si el liviano prueba hit-rate y uso diario."
else
  log "next: seguir con FTS+Engram. Registrar cada FTS-fallo con: check-rag-readiness.sh --miss \"lo que buscabas\""
fi

# --- transition push (cron only) ---
previous="unknown"
if [[ -f "$STATE_FILE" ]]; then previous="$(head -n 1 "$STATE_FILE" 2>/dev/null || echo unknown)"; fi
if [[ -z "$previous" ]]; then previous="unknown"; fi

if [[ "$state" != "$previous" ]]; then
  mkdir -p "$(dirname "$STATE_FILE")"
  printf '%s\n' "$state" > "$STATE_FILE"
  if [[ "$CRON" == 1 ]]; then
    curl -sS --max-time 15 -H "Title: rag-readiness $previous -> $state" \
      --data-binary "rag-readiness $previous -> $state: $detail" \
      "$NTFY_URL" >/dev/null 2>&1 \
      || { echo "ERROR: ntfy push failed."; exit 2; }
    echo "rag-readiness $previous -> $state: $detail"
  fi
fi
exit 0
