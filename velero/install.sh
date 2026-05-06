#!/bin/bash
# Устанавливает Velero с MinIO как S3-совместимым backend.
# Предусловие: MinIO уже запущен в namespace storage (spark/minio.yaml).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> Adding Velero Helm repo"
helm repo add vmware-tanzu https://vmware-tanzu.github.io/helm-charts
helm repo update

echo "==> Creating namespace"
kubectl create namespace velero --dry-run=client -o yaml | kubectl apply -f -

echo "==> Creating velero bucket in MinIO"
# Используем mc из временного пода — MinIO уже работает в namespace storage
kubectl run minio-setup-velero \
  --image=minio/mc:latest \
  --namespace=storage \
  --restart=Never \
  --rm \
  --attach \
  -- /bin/sh -c "
    until mc alias set local http://minio.storage.svc.cluster.local:9000 \
      \$MINIO_ROOT_USER \$MINIO_ROOT_PASSWORD; do
      echo 'waiting for minio...'; sleep 3
    done
    mc mb --ignore-existing local/velero
    echo 'bucket velero ready'
  " \
  --env="MINIO_ROOT_USER=$(kubectl get secret minio-credentials -n storage -o jsonpath='{.data.access_key}' | base64 -d)" \
  --env="MINIO_ROOT_PASSWORD=$(kubectl get secret minio-credentials -n storage -o jsonpath='{.data.secret_key}' | base64 -d)"

echo "==> Creating Velero credentials secret from MinIO credentials"
ACCESS_KEY=$(kubectl get secret minio-credentials -n storage -o jsonpath='{.data.access_key}' | base64 -d)
SECRET_KEY=$(kubectl get secret minio-credentials -n storage -o jsonpath='{.data.secret_key}' | base64 -d)

kubectl create secret generic velero-credentials \
  --namespace velero \
  --from-literal=cloud="[default]
aws_access_key_id=${ACCESS_KEY}
aws_secret_access_key=${SECRET_KEY}" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "==> Installing Velero"
helm upgrade --install velero vmware-tanzu/velero \
  --namespace velero \
  -f "${REPO_ROOT}/velero/values.yaml" \
  --wait --timeout 3m

echo "==> Waiting for Velero to be ready"
kubectl wait --for=condition=Available deployment/velero \
  -n velero --timeout=90s

echo "==> Verifying BackupStorageLocation"
kubectl get backupstoragelocation -n velero

echo "==> Applying backup schedules"
kubectl apply -f "${REPO_ROOT}/velero/schedules.yaml"

echo ""
echo "✓ Velero installed. Backup schedules:"
kubectl get schedule -n velero

echo ""
echo "Ручной бэкап:   velero backup create manual-$(date +%Y%m%d) --include-namespaces demo-prod"
echo "Список бэкапов: velero backup get"
echo "Восстановление: velero restore create --from-backup <backup-name>"
