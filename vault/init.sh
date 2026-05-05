#!/bin/bash
# Run once after first deploy of production Vault
set -euo pipefail

VAULT_NS=vault
VAULT_POD=vault-0

echo "==> Waiting for Vault pod to be ready..."
kubectl wait --for=condition=ready pod/${VAULT_POD} -n ${VAULT_NS} --timeout=120s

echo "==> Checking Vault status..."
STATUS=$(kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- vault status -format=json 2>/dev/null || true)
INITIALIZED=$(echo "${STATUS}" | python3 -c "import sys,json; print(json.load(sys.stdin).get('initialized', False))" 2>/dev/null || echo "false")

if [ "${INITIALIZED}" = "True" ] || [ "${INITIALIZED}" = "true" ]; then
  echo "Vault already initialized, checking seal status..."
  SEALED=$(echo "${STATUS}" | python3 -c "import sys,json; print(json.load(sys.stdin).get('sealed', True))" 2>/dev/null || echo "true")
  if [ "${SEALED}" = "True" ] || [ "${SEALED}" = "true" ]; then
    echo "==> Vault is sealed, unsealing..."
    UNSEAL_KEY=$(kubectl get secret vault-init-keys -n ${VAULT_NS} -o jsonpath='{.data.unseal_key}' | base64 -d)
    kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- vault operator unseal "${UNSEAL_KEY}"
  else
    echo "Vault is already unsealed."
  fi
  exit 0
fi

echo "==> Initializing Vault (1 key share for demo)..."
INIT_OUTPUT=$(kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- \
  vault operator init -key-shares=1 -key-threshold=1 -format=json)

UNSEAL_KEY=$(echo "${INIT_OUTPUT}" | python3 -c "import sys,json; print(json.load(sys.stdin)['unseal_keys_b64'][0])")
ROOT_TOKEN=$(echo "${INIT_OUTPUT}" | python3 -c "import sys,json; print(json.load(sys.stdin)['root_token'])")

echo "==> Storing init keys as Kubernetes Secret..."
kubectl create secret generic vault-init-keys \
  -n ${VAULT_NS} \
  --from-literal=unseal_key="${UNSEAL_KEY}" \
  --from-literal=root_token="${ROOT_TOKEN}" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "==> Unsealing Vault..."
kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- vault operator unseal "${UNSEAL_KEY}"

echo "==> Configuring Vault (KV, K8s auth, policies)..."
export VAULT_ADDR=http://127.0.0.1:8200

kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- \
  env VAULT_TOKEN="${ROOT_TOKEN}" \
  vault secrets enable -path=secret kv-v2 2>/dev/null || echo "KV already enabled"

kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- \
  env VAULT_TOKEN="${ROOT_TOKEN}" \
  vault auth enable kubernetes 2>/dev/null || echo "K8s auth already enabled"

kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- \
  env VAULT_TOKEN="${ROOT_TOKEN}" \
  vault write auth/kubernetes/config \
    kubernetes_host="https://kubernetes.default.svc:443"

kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- \
  env VAULT_TOKEN="${ROOT_TOKEN}" \
  vault kv put secret/demo-devops-app/config \
    db_password="changeme123" \
    api_key="demo-api-key-replace-in-prod" \
    app_secret="demo-app-secret"

# Create policy
kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- \
  env VAULT_TOKEN="${ROOT_TOKEN}" \
  sh -c 'vault policy write demo-devops-app - <<EOF
path "secret/data/demo-devops-app/*" { capabilities = ["read"] }
path "secret/metadata/demo-devops-app/*" { capabilities = ["read", "list"] }
path "sys/leases/renew" { capabilities = ["update"] }
EOF'

# Create K8s auth role for demo-app namespace
kubectl exec -n ${VAULT_NS} ${VAULT_POD} -- \
  env VAULT_TOKEN="${ROOT_TOKEN}" \
  vault write auth/kubernetes/role/demo-devops-app-demo-app \
    bound_service_account_names=demo-devops-app \
    bound_service_account_namespaces=demo-app \
    policies=demo-devops-app \
    ttl=1h

echo ""
echo "✓ Vault production setup complete"
echo ""
echo "Root token stored in: kubectl get secret vault-init-keys -n vault"
echo "Unseal key stored in: kubectl get secret vault-init-keys -n vault"
echo ""
echo "WARNING: For real production, migrate to auto-unseal with cloud KMS"
echo "         and remove the vault-init-keys secret after storing keys offline."
