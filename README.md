# demo-devops-project

Эталонный DevOps-проект: production-ready CI/CD, GitOps-доставка, полный стек наблюдаемости, управление секретами и многоуровневая безопасность для Java Spring Boot приложения на Kubernetes.

## Стек технологий

| Категория | Инструменты |
|---|---|
| Приложение | Java 21, Spring Boot 3.2, Maven |
| Контроль версий | GitHub / GitLab |
| Сборка и артефакты | Maven, JFrog Artifactory |
| Качество кода | SonarQube + JaCoCo |
| Сканирование | Trivy (образы + SBOM) |
| CI/CD | GitLab CI, Jenkins, GitHub Actions |
| Контейнеризация | Docker (многоэтапная сборка) |
| Оркестрация | Kubernetes (k3s) |
| Упаковка | Helm |
| GitOps | ArgoCD (multi-source) |
| Progressive delivery | Argo Rollouts (canary) |
| Секреты | HashiCorp Vault + External Secrets Operator |
| Admission control | Kyverno |
| TLS / Ingress | cert-manager, nginx-ingress, Let's Encrypt |
| Сетевая изоляция | NetworkPolicy (default-deny) |
| Метрики | Prometheus + Grafana Mimir |
| Логи | Loki + Promtail |
| Трейсинг | OpenTelemetry Collector + Grafana Tempo |
| Дашборды | Grafana |
| Большие данные | Apache Spark + MinIO |

## Архитектура

```
Разработчик → Git Push
                  │
        ┌─────────▼──────────┐
        │    CI Пайплайн     │  GitLab CI / Jenkins / GitHub Actions
        │  1. mvn verify     │
        │  2. SonarQube      │
        │  3. docker build   │
        │  4. trivy scan     │
        │  5. docker push    │
        │  6. update gitops  │
        └─────────┬──────────┘
                  │ коммит в gitops-репо
        ┌─────────▼──────────┐
        │      ArgoCD        │  multi-source: chart + values из разных репо
        └─────────┬──────────┘
                  │
     ┌────────────▼────────────────────────────┐
     │              Kubernetes (k3s)            │
     │                                          │
     │  ┌──────────────────────────────────┐   │
     │  │        demo-devops-app           │   │
     │  │  Argo Rollouts canary delivery   │   │
     │  │  Kyverno admission policies      │   │
     │  │  NetworkPolicy default-deny      │   │
     │  │  TLS via cert-manager / nginx    │   │
     │  └────────────┬─────────────────────┘   │
     │               │ OTLP                     │
     │  ┌────────────▼──────────────────┐       │
     │  │       OTel Collector          │       │
     │  └──────┬───────────┬────────────┘       │
     │         │           │           │        │
     │   Traces│     Metrics│     Logs │        │
     │  ┌──────▼──┐  ┌─────▼──┐  ┌───▼────┐   │
     │  │  Tempo  │  │  Mimir │  │  Loki  │   │
     │  └──────┬──┘  └─────┬──┘  └───┬────┘   │
     │         └─────────┬─┘─────────┘        │
     │               ┌───▼────┐                │
     │               │Grafana │                │
     │               └────────┘                │
     │                                          │
     │  Секреты: Vault + ESO                    │
     │  Spark jobs: client mode + MinIO         │
     └──────────────────────────────────────────┘
```

## Структура репозитория

```
demo-devops-project/
├── app/                              # Spring Boot 3.2 / Java 21
│   ├── Dockerfile                    # Многоэтапная сборка (Maven → eclipse-temurin JRE)
│   ├── pom.xml                       # OTEL, Micrometer, SonarQube, JaCoCo
│   └── src/
├── ci/
│   ├── .gitlab-ci.yml                # GitLab CI: build → test → scan → push → deploy
│   └── Jenkinsfile                   # Jenkins с Kubernetes-агентом
├── .github/
│   └── workflows/ci-cd.yml           # GitHub Actions (зеркало пайплайна)
├── helm/
│   └── demo-devops-app/
│       ├── Chart.yaml
│       ├── values.yaml
│       └── templates/
│           ├── deployment.yaml       # Активен если rollout.enabled=false
│           ├── rollout.yaml          # Argo Rollouts canary (rollout.enabled=true)
│           ├── analysis-template.yaml # Prometheus метрики для auto-rollback
│           ├── hpa.yaml              # HPA → Deployment или Rollout
│           ├── external-secret.yaml  # ESO SecretStore + ExternalSecret
│           ├── networkpolicy.yaml
│           ├── ingress.yaml
│           ├── configmap.yaml
│           ├── service.yaml
│           ├── serviceaccount.yaml
│           └── pdb.yaml
├── gitops/
│   ├── apps/                         # ArgoCD Application манифесты
│   │   ├── app-of-apps.yaml
│   │   ├── demo-devops-app-dev.yaml
│   │   ├── demo-devops-app-staging.yaml
│   │   └── demo-devops-app-prod.yaml # multi-source: chart + $values ref
│   └── environments/
│       ├── dev/demo-devops-app/values.yaml
│       ├── staging/demo-devops-app/values.yaml
│       └── prod/demo-devops-app/values.yaml   # canary: requireManualApproval
├── monitoring/
│   ├── kube-prometheus-stack/values.yaml  # Prometheus + Grafana + AlertManager
│   ├── mimir/values.yaml                  # Долгосрочное хранение метрик
│   ├── loki/values.yaml                   # Агрегация логов (SingleBinary)
│   ├── promtail/values.yaml               # Сбор логов с нод, CRI-парсинг
│   ├── tempo/values.yaml                  # Распределённый трейсинг
│   ├── otel-collector/
│   │   ├── config.yaml                    # Пайплайны: metrics/traces/logs
│   │   └── deployment.yaml
│   ├── prometheus/
│   │   ├── alerts.yaml                    # PrometheusRule
│   │   └── service-monitor.yaml
│   ├── grafana/dashboard.json
│   └── deploy.sh                          # Установка всего стека одной командой
├── vault/
│   ├── setup.sh                           # Kubernetes auth + политики + роли
│   ├── policies/demo-devops-app.hcl
│   └── vault-production.yaml
├── cert-manager/
│   ├── install.sh                         # nginx-ingress + cert-manager + ClusterIssuer
│   ├── cluster-issuers.yaml               # letsencrypt-staging + letsencrypt-prod
│   └── values.yaml
├── network-policies/
│   ├── monitoring.yaml                    # 8 политик для namespace monitoring
│   ├── spark.yaml                         # Изоляция Spark driver/executor
│   ├── storage.yaml                       # MinIO namespace
│   └── vault.yaml                         # Vault namespace
├── argo-rollouts/
│   └── values.yaml                        # Установка контроллера
├── kyverno/
│   ├── install.sh
│   ├── values.yaml                        # failurePolicy: Ignore (fail-open)
│   └── policies/
│       ├── disallow-privileged.yaml       # Enforce: запрет privileged (кластерная)
│       ├── disallow-latest-tag.yaml       # Enforce: запрет тега :latest
│       ├── require-pod-security.yaml      # Enforce: runAsNonRoot, readOnly, no escalation
│       ├── require-resource-limits.yaml   # Enforce: обязательные limits
│       ├── require-labels.yaml            # Audit: стандартные k8s labels
│       └── restrict-image-registry.yaml  # Enforce: только корпоративный registry
├── spark/
│   ├── metrics_aggregator.py
│   ├── spark-job-k8s.yaml
│   └── minio.yaml
└── docker-compose.yml                     # Локальный стенд
```

## CI/CD Пайплайн

```
git push
  └─► CI триггер (GitLab CI / Jenkins / GitHub Actions)
        ├─ mvn clean verify          сборка + unit-тесты + JaCoCo coverage
        ├─ mvn sonar:sonar           SonarQube quality gate
        ├─ docker build              многоэтапная сборка → image.tar артефакт
        ├─ trivy image scan          HIGH/CRITICAL → fail; отчёт в артефактах
        ├─ docker push               загрузка того же image.tar → Artifactory
        └─ [только main] update-gitops
              git pull --rebase      retry-петля защита от race condition
              sed image.tag → gitops/environments/prod/values.yaml
              git push
                    └─► ArgoCD обнаруживает изменение → Argo Rollouts canary
```

### Окружения

| Среда | Синхронизация ArgoCD | Реплики | Canary | OTEL Sampling |
|---|---|---|---|---|
| dev | Авто | 1 | выключен | 100% |
| staging | Авто | 2 | авто-rollback | 50% |
| prod | Ручная | 3 | ручное промо | 10% |

## Canary-доставка (Argo Rollouts)

Prod использует `rollout.enabled: true`. Схема шагов:

```
Новая версия
  → 20% трафика (setWeight)
  → пауза 5m
  → AnalysisRun: error_rate ≤ 5%, p99_latency ≤ 500ms
  → 50% трафика
  → ручное подтверждение (requireManualApproval)
  → AnalysisRun (повтор)
  → 100% (stable)

Если AnalysisRun FAILED → автоматический откат на stable
```

```bash
# Промо вручную
kubectl argo rollouts promote demo-devops-app -n demo-prod

# Откат вручную
kubectl argo rollouts abort demo-devops-app -n demo-prod

# Наблюдение
kubectl argo rollouts get rollout demo-devops-app -n demo-prod --watch
```

## Политики безопасности (Kyverno)

| Политика | Режим | Область |
|---|---|---|
| disallow-privileged | Enforce | весь кластер (кроме kube-system) |
| disallow-latest-tag | Enforce | demo-* namespaces |
| require-pod-security | Enforce | runAsNonRoot, readOnly FS, no escalation, drop ALL |
| require-resource-limits | Enforce | обязательные cpu/memory limits |
| restrict-image-registry | Enforce | только artifactory.company.com/docker |
| require-labels | Audit | app.kubernetes.io/name |

```bash
# Статус политик
kubectl get clusterpolicy

# Нарушения
kubectl get policyreport -A
```

## Наблюдаемость

Три сигнала доступны в едином интерфейсе Grafana с корреляцией между ними:

| Сигнал | Источник | Хранилище | Retention |
|---|---|---|---|
| Метрики | Prometheus → OTel | Mimir | 30d |
| Логи | Promtail → Loki | Loki (local-path PV) | 7d |
| Трейсы | OTLP → OTel | Tempo | 24h |

Grafana настроена с `derivedFields`: из лога по `traceId` — клик → Tempo. Из трейса → связанные логи в Loki.

## Быстрый старт

### Предварительные требования

```bash
# Kubernetes (k3s)
curl -sfL https://get.k3s.io | sh -

# Helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# ArgoCD CLI
curl -sSL -o argocd https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
chmod +x argocd && mv argocd /usr/local/bin/
```

### Установка инфраструктуры

```bash
# 1. TLS: nginx-ingress + cert-manager + Let's Encrypt
bash cert-manager/install.sh

# 2. Секреты: Vault + External Secrets Operator
bash vault/setup.sh

# 3. Стек наблюдаемости: Prometheus + Mimir + Loki + Tempo + Grafana
bash monitoring/deploy.sh

# 4. Kyverno (после деплоя workload-ов — Enforce-политики блокируют несоответствующие поды)
bash kyverno/install.sh

# 5. Argo Rollouts
helm upgrade --install argo-rollouts argo-rollouts/argo-rollouts \
  --namespace argo-rollouts --create-namespace \
  -f argo-rollouts/values.yaml

# 6. ArgoCD app-of-apps
kubectl apply -f gitops/apps/app-of-apps.yaml
```

### Ручной деплой через Helm

```bash
helm upgrade --install demo-devops-app ./helm/demo-devops-app \
  --namespace demo-prod --create-namespace \
  --values gitops/environments/prod/demo-devops-app/values.yaml \
  --set image.tag=<git-sha>
```

## Локальная разработка

```bash
docker compose up -d

# Эндпоинты
open http://localhost:8080/api/hello
open http://localhost:8080/actuator/health

# Мониторинг
open http://localhost:3000   # Grafana  (admin/admin)
open http://localhost:9090   # Prometheus
open http://localhost:3100   # Loki
open http://localhost:3200   # Tempo

# Секреты
open http://localhost:8200   # Vault UI (token: dev-root-token)
```

## Ключевые архитектурные решения

- **multi-source ArgoCD** — Helm chart в `demo-devops-project`, values в отдельном `gitops` репо; `ref: values` позволяет обновлять конфиги без изменения chart
- **docker save/load в CI** — образ, прошедший Trivy scan, является тем же образом, который пушится в registry (не пересобирается)
- **Kyverno failurePolicy: Ignore** — Kyverno работает в fail-open режиме; падение admission webhook не блокирует кластер
- **NetworkPolicy default-deny** — трафик между namespace-ами запрещён по умолчанию, разрешения явно описаны
- **Vault Kubernetes auth** — поды аутентифицируются через ServiceAccount токен, статических credentials нет
- **isNaN guard в AnalysisTemplate** — защита от деления на ноль при анализе canary-пода без трафика
- **Promtail CRI pipeline** — JSON-логи Spring Boot парсятся, `level` и `traceId` поднимаются в label/структурированные поля Loki
