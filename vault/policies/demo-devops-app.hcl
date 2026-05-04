# Политика Vault для demo-devops-app
# Приложение может только читать свои секреты — никаких лишних прав

# Секреты приложения (API ключи, пароли БД)
path "secret/data/demo-devops-app/*" {
  capabilities = ["read"]
}

# Метаданные секретов (для проверки версии)
path "secret/metadata/demo-devops-app/*" {
  capabilities = ["read", "list"]
}

# Динамические credentials для PostgreSQL
path "database/creds/demo-devops-app-role" {
  capabilities = ["read"]
}

# Обновление lease (чтобы credentials не протухли)
path "sys/leases/renew" {
  capabilities = ["update"]
}
