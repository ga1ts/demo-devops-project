# demo-devops-project

Эталонный DevOps-проект, демонстрирующий production-ready CI/CD пайплайн, GitOps-доставку, стек наблюдаемости и управление секретами для Java Spring Boot приложения на Kubernetes.

## Стек технологий

| Категория | Инструменты |
|---|---|
| Контроль версий | GitHub / GitLab |
| Сборка и артефакты | Maven, JFrog Artifactory |
| Качество кода | SonarQube + JaCoCo |
| Сканирование безопасности | Trivy |
| CI/CD | Jenkins, GitLab CI, GitHub Actions |
| Контейнеризация | Docker (многоэтапная сборка) |
| Оркестрация | Kubernetes |
| Упаковка | Helm |
| GitOps | ArgoCD |
| Секреты | HashiCorp Vault + External Secrets Operator |
| Метрики | Prometheus, Grafana Mimir |
| Трейсинг | OpenTelemetry, Grafana Tempo |
| Дашборды | Grafana |
| Большие данные | Apache Spark |

## Архитектура

```
Разработчик → Git Push
                  │
        ┌─────────▼──────────┐
        │    CI Пайплайн     │  (Jenkins / GitLab CI / GitHub Actions)
        │  1. Сборка          │
        │  2. Unit-тесты      │
        │  3. SonarQube       │
        │  4. Docker Build    │
        │  5. Trivy Scan      │
        │  6. Push → JFrog    │
        └─────────┬──────────┘
                  │ обновление тега образа
        ┌─────────▼──────────┐
        │   GitOps-репо      │  (gitops/environments/*/values.yaml)
        └─────────┬──────────┘
                  │ синхронизация
        ┌─────────▼──────────┐
        │      ArgoCD        │  следит за Git, деплоит в K8s
        └─────────┬──────────┘
                  │
     ┌────────────▼────────────┐
     │       Kubernetes        │
     │  ┌───────────────────┐  │
     │  │  demo-devops-app  │  │  Helm chart, 3 среды: dev/staging/prod
     │  └────────┬──────────┘  │
     │           │ OTLP        │
     │  ┌────────▼──────────┐  │
     │  │  OTel Collector   │  │
     │  └──┬─────────────┬──┘  │
     │     │ Трейсы       │ Метрики
     │  ┌──▼──┐      ┌────▼──┐ │
     │  │Tempo│      │ Mimir │ │
     │  └──┬──┘      └────┬──┘ │
     │     └──────┬───────┘    │
     │        ┌───▼────┐       │
     │        │Grafana │       │
     │        └────────┘       │
     │  Секреты: Vault + ESO   │
     └─────────────────────────┘
```

## Структура репозитория

```
demo-devops-project/
├── app/                        # Spring Boot 3.2 / Java 21
│   ├── Dockerfile              # Многоэтапная сборка (Maven → runtime)
│   ├── pom.xml                 # Зависимости: OTEL, Prometheus, SonarQube
│   └── src/
├── ci/                         # Определения пайплайнов
│   ├── Jenkinsfile             # Jenkins (K8s-агент)
│   └── .gitlab-ci.yml          # GitLab CI
├── .github/
│   └── workflows/
│       └── ci-cd.yml           # GitHub Actions
├── helm/
│   └── demo-devops-app/        # Helm chart
│       ├── Chart.yaml
│       ├── values.yaml
│       └── templates/
├── gitops/
│   ├── apps/                   # ArgoCD Application манифесты
│   └── environments/           # Helm values по средам (dev/staging/prod)
├── monitoring/
│   ├── prometheus/             # PrometheusRule + ServiceMonitor
│   ├── grafana/                # Dashboard JSON + provisioning
│   ├── otel-collector/         # Конфиг и K8s Deployment OTel Collector
│   ├── tempo/                  # Helm values Grafana Tempo
│   └── mimir/                  # Helm values Grafana Mimir
├── vault/                      # Политики Vault + ESO
├── spark/                      # Apache Spark job для обработки метрик
└── docker-compose.yml          # Локальный стенд разработки
```

## CI/CD Пайплайн

### Схема работы

```
git push
  └─► Триггер CI
        ├─ mvn clean verify         (сборка + unit-тесты + JaCoCo)
        ├─ mvn sonar:sonar          (SonarQube quality gate)
        ├─ docker build             (многоэтапная сборка)
        ├─ trivy image scan         (HIGH/CRITICAL → fail)
        ├─ docker push → Artifactory
        └─ [только main] обновить gitops/environments/prod/values.yaml
                              └─► ArgoCD обнаруживает изменение → деплой
```

### Окружения

| Среда | Синхронизация | Реплики | OTEL Sampling |
|---|---|---|---|
| dev | Авто | 1 | 100% |
| staging | Авто | 2 | 50% |
| prod | Ручная | 3 | 10% |

## Локальная разработка

Требования: Docker Desktop, `docker compose`

```bash
# Запустить полный локальный стенд (приложение + мониторинг + vault)
docker compose up -d

# Приложение
open http://localhost:8080/api/hello
open http://localhost:8080/actuator/health

# Мониторинг
open http://localhost:3000          # Grafana (admin/admin)
open http://localhost:9090          # Prometheus
open http://localhost:3200          # Grafana Tempo

# Секреты
open http://localhost:8200          # Vault UI (token: dev-root-token)
```

## Деплой в Kubernetes

### Предварительные требования

```bash
# Секрет для Artifactory registry
kubectl create secret docker-registry artifactory-registry-secret \
  --docker-server=artifactory.company.com \
  --docker-username=<пользователь> \
  --docker-password=<токен> \
  -n demo-prod

# Установка ArgoCD
kubectl create namespace argocd
kubectl apply -n argocd \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# Bootstrap GitOps (паттерн app-of-apps)
kubectl apply -f gitops/apps/app-of-apps.yaml
```

### Ручной деплой через Helm (без ArgoCD)

```bash
helm upgrade --install demo-devops-app ./helm/demo-devops-app \
  --namespace demo-prod \
  --create-namespace \
  --values gitops/environments/prod/demo-devops-app/values.yaml \
  --set image.tag=<git-sha>
```

## Настройка Vault

```bash
# Первоначальная настройка кластера
bash vault/setup.sh

# Запись секретов приложения
vault kv put secret/demo-devops-app/config \
  db_password="<пароль>" \
  api_key="<ключ>"
```

## Стек мониторинга

```bash
# Установка Grafana Mimir (долгосрочное хранение метрик)
helm upgrade --install mimir grafana/mimir-distributed \
  -f monitoring/mimir/values.yaml \
  --namespace monitoring --create-namespace

# Установка Grafana Tempo (распределённый трейсинг)
helm upgrade --install tempo grafana/tempo \
  -f monitoring/tempo/values.yaml \
  --namespace monitoring

# Установка OpenTelemetry Collector
kubectl apply -f monitoring/otel-collector/deployment.yaml

# Импорт дашборда Grafana
# monitoring/grafana/dashboard.json → Grafana → Dashboards → Import
```

## Apache Spark

Директория `spark/` содержит Spark job для агрегации метрик приложения из объектного хранилища.

```bash
# Запуск Spark job в Kubernetes
spark-submit \
  --master k8s://https://<k8s-api>:6443 \
  --deploy-mode cluster \
  --name metrics-aggregator \
  --conf spark.kubernetes.container.image=spark:3.5-scala2.12 \
  spark/metrics_aggregator.py
```

## Ключевые архитектурные решения

- **Многоэтапный Dockerfile** — финальный образ содержит только JRE, без инструментов сборки
- **GitOps** — Git является единственным источником истины; ArgoCD обеспечивает соответствие состояния
- **Ручная синхронизация prod** — защита от случайных деплоев в продакшн
- **Vault Agent Injector** — секреты никогда не попадают в логи CI и в etcd в открытом виде
- **readOnlyRootFilesystem** — контейнер не может писать за пределами /tmp и /app/logs
- **PodDisruptionBudget** — rolling update никогда не снимает все поды одновременно
- **Mimir** — заменяет долгосрочное хранилище Prometheus; Prometheus становится только скрейпером
