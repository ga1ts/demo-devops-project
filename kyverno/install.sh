#!/bin/bash
# Устанавливает Kyverno и применяет политики безопасности.
# Запускать после того как основные workload-ы уже работают —
# иначе Kyverno в Enforce-режиме заблокирует их деплой.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> Adding Kyverno Helm repo"
helm repo add kyverno https://kyverno.github.io/kyverno
helm repo update

echo "==> Installing Kyverno"
helm upgrade --install kyverno kyverno/kyverno \
  --namespace kyverno --create-namespace \
  -f "${REPO_ROOT}/kyverno/values.yaml" \
  --wait --timeout 3m

echo "==> Waiting for Kyverno admission controller to be ready"
kubectl wait --for=condition=Available deployment/kyverno \
  -n kyverno --timeout=90s

echo "==> Applying security policies"
kubectl apply -f "${REPO_ROOT}/kyverno/policies/"

echo "==> Verifying policies"
kubectl get clusterpolicy

echo ""
echo "✓ Kyverno installed with $(ls ${REPO_ROOT}/kyverno/policies/*.yaml | wc -l) policies"
echo ""
echo "Enforce policies (блокируют нарушения):"
kubectl get clusterpolicy -o jsonpath='{range .items[?(@.spec.validationFailureAction=="Enforce")]}{.metadata.name}{"\n"}{end}'
echo ""
echo "Audit policies (только логируют):"
kubectl get clusterpolicy -o jsonpath='{range .items[?(@.spec.validationFailureAction=="Audit")]}{.metadata.name}{"\n"}{end}'
echo ""
echo "Проверить нарушения: kubectl get policyreport -A"
