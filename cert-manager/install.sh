#!/bin/bash
# Устанавливает nginx-ingress + cert-manager + ClusterIssuers.
# Запускать до monitoring/deploy.sh — оба зависят от ingress-класса.
#
# Использование:
#   ACME_EMAIL=you@company.com bash cert-manager/install.sh
set -euo pipefail

ACME_EMAIL="${ACME_EMAIL:-admin@company.com}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> Adding Helm repos"
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo add jetstack     https://charts.jetstack.io
helm repo update

# ─── nginx Ingress Controller ─────────────────────────────────────────────────
echo "==> Deploying nginx Ingress Controller"
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx --create-namespace \
  --set controller.service.type=NodePort \
  --set controller.service.nodePorts.http=30080 \
  --set controller.service.nodePorts.https=30443 \
  --set controller.metrics.enabled=true \
  --set controller.metrics.serviceMonitor.enabled=true \
  --set controller.metrics.serviceMonitor.namespace=monitoring \
  --set controller.metrics.serviceMonitor.additionalLabels.release=kube-prom \
  --wait --timeout 3m

# ─── cert-manager ─────────────────────────────────────────────────────────────
echo "==> Deploying cert-manager"
helm upgrade --install cert-manager jetstack/cert-manager \
  --namespace cert-manager --create-namespace \
  -f "${REPO_ROOT}/cert-manager/values.yaml" \
  --wait --timeout 3m

echo "==> Waiting for cert-manager webhooks to be ready"
kubectl wait --for=condition=Available deployment \
  -l app.kubernetes.io/instance=cert-manager \
  -n cert-manager \
  --timeout=60s

# ─── ClusterIssuers ───────────────────────────────────────────────────────────
echo "==> Applying ClusterIssuers (email: ${ACME_EMAIL})"
sed "s/admin@company.com/${ACME_EMAIL}/g" \
  "${REPO_ROOT}/cert-manager/cluster-issuers.yaml" | kubectl apply -f -

echo "==> Verifying ClusterIssuers"
kubectl get clusterissuer

echo ""
echo "✓ nginx-ingress + cert-manager deployed"
echo ""
echo "Ingress ports:"
echo "  HTTP:  $(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="ExternalIP")].address}'):30080"
echo "  HTTPS: $(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="ExternalIP")].address}'):30443"
echo ""
echo "ClusterIssuers:"
echo "  letsencrypt-staging — dev/staging environments"
echo "  letsencrypt-prod    — production"
