#!/usr/bin/env bash
# ntfy-topics.sh — canonical ntfy topics + where each is used in-repo.
# Read-only by default: no server contact. ntfy has no topic-inventory API
# (a topic materializes on first publish), so "ls topics" means the normative
# list plus live repo usages. Run: mise run ntfy:topics
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== canonical topics (docs/conventions/ntfy-topics-and-auth.md §1) =="
printf '%-20s %s\n' "athanor-critical" "severity critical (phone-worthy in seconds)"
printf '%-20s %s\n' "athanor-system" "infrastructure / security / networking / storage"
printf '%-20s %s\n' "athanor-services" "apps"
printf '%-20s %s\n' "athanor-flux" "Flux GitOps reconciliation events"
echo
echo "== routing (alertgroup/severity -> topic; alerts-manager-ntfy.yaml) =="
grep -n "athanor-critical\|athanor-system\|athanor-services\|athanor-flux" \
  infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml \
  | head -n 12
echo
echo "== VMRule alerts per group (who pages which topic) =="
grep -rn "alertgroup:" infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/ \
  | head -n 20
echo
echo "== registry refs =="
grep -rln "athanor-system\|athanor-services\|athanor-critical\|athanor-flux" \
  docs/guides/observability-stack.md apps/observability/ntfy/base/README.md 2>/dev/null
