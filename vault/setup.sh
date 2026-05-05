#!/bin/bash
# Скрипт первичной настройки Vault для demo-devops-app
# Запускать один раз после установки Vault

set -euo pipefail

APP_NAME="demo-devops-app"
K8S_NAMESPACE_DEV="demo-dev"
K8S_NAMESPACE_STAGING="demo-staging"
K8S_NAMESPACE_PROD="demo-prod"
K8S_NAMESPACE_PROD_ACTUAL="demo-app"
SA_NAME="demo-devops-app"

echo "==> Включаем KV v2 secrets engine"
vault secrets enable -path=secret kv-v2 2>/dev/null || echo "KV уже включён"

echo "==> Создаём секреты приложения"
vault kv put secret/${APP_NAME}/config \
  db_password="changeme123" \
  api_key="demo-api-key-replace-in-prod"

echo "==> Создаём политику"
vault policy write ${APP_NAME} vault/policies/${APP_NAME}.hcl

echo "==> Включаем Kubernetes Auth"
vault auth enable kubernetes 2>/dev/null || echo "K8s auth уже включён"

echo "==> Настраиваем K8s Auth"
vault write auth/kubernetes/config \
  kubernetes_host="https://${KUBERNETES_PORT_443_TCP_ADDR}:443" \
  token_reviewer_jwt="$(cat /var/run/secrets/kubernetes.io/serviceaccount/token)" \
  kubernetes_ca_cert="$(cat /var/run/secrets/kubernetes.io/serviceaccount/ca.crt)"

echo "==> Создаём роли для каждого namespace"
for NS in ${K8S_NAMESPACE_DEV} ${K8S_NAMESPACE_STAGING} ${K8S_NAMESPACE_PROD} ${K8S_NAMESPACE_PROD_ACTUAL}; do
  vault write auth/kubernetes/role/${APP_NAME}-${NS} \
    bound_service_account_names=${SA_NAME} \
    bound_service_account_namespaces=${NS} \
    policies=${APP_NAME} \
    ttl=1h

  echo "   Роль создана для namespace: ${NS}"
done

echo "==> Включаем Database secrets engine"
vault secrets enable database 2>/dev/null || echo "Database engine уже включён"

echo "==> Настраиваем PostgreSQL connection"
vault write database/config/${APP_NAME}-db \
  plugin_name=postgresql-database-plugin \
  allowed_roles="${APP_NAME}-role" \
  connection_url="postgresql://{{username}}:{{password}}@postgres.demo-prod.svc.cluster.local:5432/appdb?sslmode=require" \
  username="vault_admin" \
  password="vault_admin_password"

echo "==> Создаём роль для динамических credentials"
vault write database/roles/${APP_NAME}-role \
  db_name=${APP_NAME}-db \
  creation_statements="CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '{{password}}' VALID UNTIL '{{expiration}}'; GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO \"{{name}}\";" \
  default_ttl="1h" \
  max_ttl="24h"

echo "✓ Vault настроен для ${APP_NAME}"
