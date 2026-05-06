#!/bin/bash
set -euo pipefail

NAMESPACE=monitoring
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> Adding Helm repos"
helm repo add grafana https://grafana.github.io/helm-charts
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

echo "==> Deploying Loki (log aggregation)"
helm upgrade --install loki grafana/loki \
  -n ${NAMESPACE} \
  -f "${REPO_ROOT}/monitoring/loki/values.yaml" \
  --wait --timeout 5m

echo "==> Deploying Promtail (log collector DaemonSet)"
helm upgrade --install promtail grafana/promtail \
  -n ${NAMESPACE} \
  -f "${REPO_ROOT}/monitoring/promtail/values.yaml" \
  --wait --timeout 3m

echo "==> Deploying Mimir (long-term metrics)"
helm upgrade --install mimir grafana/mimir-distributed \
  -n ${NAMESPACE} \
  -f "${REPO_ROOT}/monitoring/mimir/values.yaml" \
  --wait --timeout 5m

echo "==> Deploying Tempo (distributed tracing)"
helm upgrade --install tempo grafana/tempo \
  -n ${NAMESPACE} \
  -f "${REPO_ROOT}/monitoring/tempo/values.yaml" \
  --wait --timeout 5m

echo "==> Deploying OTel Collector"
kubectl apply -f "${REPO_ROOT}/monitoring/otel-collector/deployment.yaml"

echo "==> Applying ServiceMonitor"
kubectl apply -f "${REPO_ROOT}/monitoring/prometheus/service-monitor.yaml"

echo "==> Patching Prometheus remote_write → Mimir"
PROM_RELEASE=$(helm list -n ${NAMESPACE} -q | grep -i prometheus | head -1)
helm upgrade "${PROM_RELEASE}" prometheus-community/kube-prometheus-stack \
  -n ${NAMESPACE} \
  --reuse-values \
  --set prometheus.prometheusSpec.remoteWrite[0].url="http://mimir-nginx.monitoring.svc.cluster.local/api/v1/push" \
  --set "prometheus.prometheusSpec.remoteWrite[0].headers.X-Scope-OrgID=demo"

echo "==> Patching Grafana datasources ConfigMap"
GRAFANA_CM=$(kubectl get cm -n ${NAMESPACE} -l grafana_datasource=1 -o name | head -1)
if [ -n "${GRAFANA_CM}" ]; then
  kubectl create configmap grafana-extra-datasources \
    -n ${NAMESPACE} \
    --from-file="${REPO_ROOT}/monitoring/grafana/provisioning/datasources/datasources.yaml" \
    --dry-run=client -o yaml | \
    kubectl label --local -f - grafana_datasource=1 -o yaml | \
    kubectl apply -f -
else
  kubectl create configmap grafana-extra-datasources \
    -n ${NAMESPACE} \
    --from-file="${REPO_ROOT}/monitoring/grafana/provisioning/datasources/datasources.yaml"
  kubectl label configmap grafana-extra-datasources \
    -n ${NAMESPACE} \
    grafana_datasource=1
fi

echo "==> Verifying deployments"
kubectl rollout status deployment/otel-collector -n ${NAMESPACE} --timeout=120s
kubectl get pods -n ${NAMESPACE} | grep -E "mimir|tempo|otel"

echo "✓ Monitoring stack deployed successfully"
echo ""
echo "Endpoints:"
echo "  Grafana:    http://$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type==\"ExternalIP\")].address}'):$(kubectl get svc -n ${NAMESPACE} -l app.kubernetes.io/name=grafana -o jsonpath='{.items[0].spec.ports[0].nodePort}' 2>/dev/null || echo '30030')"
echo "  Tempo:      http://tempo.monitoring.svc.cluster.local:3100 (cluster-internal)"
echo "  Mimir:      http://mimir-nginx.monitoring.svc.cluster.local/prometheus (cluster-internal)"
echo "  OTel gRPC:  http://otel-collector.monitoring.svc.cluster.local:4317 (cluster-internal)"
