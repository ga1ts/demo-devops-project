#!/bin/bash
# Проверяет, что все YOUR_* плейсхолдеры заменены перед деплоем.
# Выходит с кодом 1, если найдены незамененные плейсхолдеры.
#
# Использование:
#   bash scripts/check-config.sh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

PLACEHOLDERS=(
  YOUR_REGISTRY
  YOUR_APP_REPO
  YOUR_GITOPS_REPO
  YOUR_DOMAIN
  YOUR_EMAIL
  YOUR_GRAFANA_PASSWORD
  YOUR_SONAR_URL
  YOUR_CI_GIT_EMAIL
  YOUR_WIKI_URL
)

PATTERN=$(IFS='|'; echo "${PLACEHOLDERS[*]}")

echo "==> Scanning for unreplaced placeholders..."

FOUND=$(grep -rn \
  --include="*.yaml" \
  --include="*.yml" \
  --include="*.sh" \
  --include="*.json" \
  --include="*.env" \
  -E "$PATTERN" \
  "$REPO_ROOT" \
  --exclude-dir=".git" \
  --exclude="check-config.sh" \
  2>/dev/null || true)

if [ -z "$FOUND" ]; then
  echo "✓ No unreplaced placeholders found."
  exit 0
fi

echo ""
echo "ERROR: Found unreplaced placeholders:"
echo "$FOUND"
echo ""
echo "Replace the following placeholders before deploying:"
for p in "${PLACEHOLDERS[@]}"; do
  echo "  $p"
done
exit 1
