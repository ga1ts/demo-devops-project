# devops-project

DevOps-проект: production-ready CI/CD, GitOps-доставка, полный стек наблюдаемости, управление секретами и многоуровневая безопасность для Java Spring Boot приложения на Kubernetes.
Данный проект продузумеваелся как коробочное решение, скачал достал и развернул)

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

> Репозиторий содержит три реализации пайплайна — GitLab CI, Jenkins и GitHub Actions — как **reference implementations** для сравнения подходов. В реальном проекте выбирается одна система.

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

### Алертинг

Alertmanager маршрутизирует уведомления по severity в отдельные Slack-каналы:

| Severity | Receiver | Канал |
|---|---|---|
| critical | slack-critical | `#alerts-critical` |
| warning | slack-warnings | `#alerts-warnings` |
| Watchdog / InfoInhibitor | null | — (системные алерты заглушены) |

Настроены алерты (`monitoring/prometheus/alerts.yaml`):

| Алерт | Условие | Severity |
|---|---|---|
| `DemoAppDown` | нет живых подов > 1m | critical |
| `DemoAppHighErrorRate` | 5xx rate > 5% за 5m | critical |
| `DemoAppHighLatency` | P95 latency > 1s за 5m | warning |
| `DemoAppHighHeapUsage` | JVM heap > 85% за 10m | warning |
| `DemoAppCrashLooping` | рестарты > 3 за 15m | critical |
| `CertificateExpiringSoon` | TLS cert истекает < 14d | warning |
| `CertificateNotReady` | cert-manager не может выпустить cert | critical |

Webhook URL не хранится в values.yaml — передаётся через Secret:

```bash
kubectl create secret generic alertmanager-slack-secret \
  --from-literal=slack-webhook-url=https://hooks.slack.com/services/XXX/YYY/ZZZ \
  -n monitoring
```

> В production Slack webhook рекомендуется хранить в Vault и синхронизировать через ESO — так же, как и остальные секреты приложения.

### Масштабирование OTel Collector

По умолчанию развёртывается 1 реплика (single point of failure). Для production:

```yaml
# monitoring/otel-collector/deployment.yaml
spec:
  replicas: 2          # минимум для HA
```

При масштабировании трейсы нужно направлять через балансировщик с `load_balancing` exporter вместо прямого OTLP, чтобы spans одного trace попадали на один коллектор.

## Быстрый старт

### Подготовка репозитория

```bash
# 1. Клонировать репозиторий
git clone https://github.com/YOUR_APP_REPO demo-devops-project
cd demo-devops-project

# 2. Заменить все YOUR_* плейсхолдеры на реальные значения.
#    Список плейсхолдеров и их смысл:
#
#    YOUR_REGISTRY       — адрес Docker registry (например: registry.example.com)
#    YOUR_APP_REPO       — URL этого репозитория (GitHub / GitLab)
#    YOUR_GITOPS_REPO    — URL GitOps-репозитория (может совпадать с APP_REPO)
#    YOUR_DOMAIN         — базовый домен (например: example.com)
#    YOUR_EMAIL          — email для Let's Encrypt ACME (получает уведомления об истечении TLS)
#    YOUR_GRAFANA_PASSWORD — пароль Grafana admin
#    YOUR_SONAR_URL      — URL SonarQube-сервера
#    YOUR_CI_GIT_EMAIL   — email для коммитов CI-бота в gitops-репо
#    YOUR_WIKI_URL       — базовый URL wiki (runbook-ссылки в алертах)

# 3. Проверить, что ни один плейсхолдер не остался
bash scripts/check-config.sh
```

### Минимальные требования к кластеру

| Ресурс | Минимум | Рекомендуется |
|---|---|---|
| CPU | 4 vCPU | 8 vCPU |
| RAM | 8 GB | 16 GB |
| Диск | 40 GB | 100 GB |
| ОС | Linux (Ubuntu 22.04 / Debian 12) | — |

> Полный стек (Mimir + Loki + Tempo + Vault + OTel + Grafana) потребляет ~4-5 GB RAM в idle.
> На k3s с 2 GB RAM запустить не получится.

### Предварительные требования

```bash
# Kubernetes (k3s)
curl -sfL https://get.k3s.io | sh -

# Helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# ArgoCD CLI
curl -sSL -o argocd https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
chmod +x argocd && mv argocd /usr/local/bin/

# Velero CLI
curl -sSL https://github.com/vmware-tanzu/velero/releases/latest/download/velero-linux-amd64.tar.gz \
  | tar -xz --strip-components=1 -C /usr/local/bin velero-*-linux-amd64/velero
```

### Установка инфраструктуры

```bash
# 1. TLS: nginx-ingress + cert-manager + Let's Encrypt
bash cert-manager/install.sh

# 2. Секреты: Vault + External Secrets Operator
bash vault/setup.sh

# 3. Стек наблюдаемости: Prometheus + Mimir + Loki + Tempo + Grafana
bash monitoring/deploy.sh

# 4. MinIO (объектное хранилище для Spark и Velero)
kubectl apply -f spark/minio.yaml

# 5. Velero: backup & disaster recovery (backend — MinIO)
bash velero/install.sh

# 6. Argo Rollouts
helm upgrade --install argo-rollouts argo-rollouts/argo-rollouts \
  --namespace argo-rollouts --create-namespace \
  -f argo-rollouts/values.yaml

# 7. ArgoCD app-of-apps (деплоит приложение во все среды)
kubectl apply -f gitops/apps/app-of-apps.yaml

# 8. NetworkPolicy — применить после запуска всех компонентов
kubectl apply -f network-policies/

# 9. Kyverno — устанавливается последним, после того как все workload-ы запущены.
#    Enforce-режим блокирует несоответствующие поды при создании.
#    На работающие поды политики не влияют до их пересоздания.
bash kyverno/install.sh
```

### Проверка после установки

```bash
# Все поды запущены
kubectl get pods -A | grep -v Running | grep -v Completed

# ArgoCD: приложение синхронизировано
kubectl get application -n argocd

# Kyverno: политики активны
kubectl get clusterpolicy

# Velero: schedules созданы
velero schedule get

# Grafana доступна
curl -s http://<NODE_IP>:30300/api/health | grep ok

# Приложение отвечает
curl http://<NODE_IP>:30808/api/hello
curl http://<NODE_IP>:30808/actuator/health
```

### Ручной деплой через Helm

```bash
helm upgrade --install demo-devops-app ./helm/demo-devops-app \
  --namespace demo-prod --create-namespace \
  --values gitops/environments/prod/demo-devops-app/values.yaml \
  --set image.tag=<git-sha>
```

## Приложение

Spring Boot 3.2 / Java 21, REST API с встроенной инструментацией для наблюдаемости.

### Эндпоинты

| Метод | Путь | Описание |
|---|---|---|
| GET | `/api/hello` | Основной эндпоинт — возвращает `message`, `version`, `environment` |
| GET | `/api/info` | Метаданные приложения + версия JVM |
| GET | `/actuator/health` | Liveness / Readiness probe для Kubernetes |
| GET | `/actuator/prometheus` | Prometheus metrics scrape endpoint |

### Метрики (Micrometer → Prometheus)

- `app_requests_total` (counter) — количество запросов на `/api/hello`, тег `endpoint`
- `http_server_requests_seconds` (histogram) — latency всех HTTP-запросов по статусу/методу/пути
- Стандартные JVM-метрики: `jvm_memory_*`, `jvm_gc_*`, `jvm_threads_*`

### Трейсинг (OpenTelemetry)

Каждый запрос `/api/hello` создаёт span `hello-handler`. `traceId` автоматически попадает в MDC логов (через `micrometer-tracing-bridge-otel`), что позволяет Promtail поднять его в structured field и построить корреляцию лог → трейс в Grafana.

```json
{
  "level": "INFO",
  "message": "Handling /api/hello request",
  "traceId": "4bf92f3577b34da6a3ce929d0e0e4736",
  "spanId": "00f067aa0ba902b7"
}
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

## Backup & Disaster Recovery (Velero)

Velero использует MinIO (уже в кластере) как S3-совместимый backend. Для `local-path` PV применяется file-system backup через Node Agent (restic/kopia) — CSI VolumeSnapshot с этим provisioner не поддерживается.

| Расписание | Namespace-ы | Retention | Время |
|---|---|---|---|
| `daily-full` | demo-*, monitoring, storage | 7 дней | 02:00 UTC |
| `daily-vault` | vault | 30 дней | 02:30 UTC |
| `weekly-cluster` | все (cluster-scoped) | 28 дней | вс 03:00 UTC |

```bash
# Ручной бэкап
velero backup create manual-$(date +%Y%m%d) --include-namespaces demo-prod

# Список бэкапов
velero backup get

# Статус и детали бэкапа
velero backup describe <backup-name> --details
```

### Disaster Recovery: восстановление на чистом кластере

Сценарий: полная потеря ноды, поднимается новый k3s-кластер с MinIO.

```bash
# 1. Установить Velero на новый кластер (MinIO должен быть доступен)
bash velero/install.sh

# 2. Убедиться что бэкапы видны
velero backup get

# 3. Восстановить prod-окружение из последнего daily-full
velero restore create restore-prod-$(date +%Y%m%d) \
  --from-schedule daily-full \
  --include-namespaces demo-prod,monitoring,storage \
  --wait

# 4. Проверить статус восстановления
velero restore describe restore-prod-$(date +%Y%m%d)
kubectl get pods -n demo-prod

# 5. Восстановить Vault (отдельно, с большим retention)
velero restore create restore-vault-$(date +%Y%m%d) \
  --from-schedule daily-vault \
  --include-namespaces vault \
  --wait
```

> **Важно:** после восстановления Vault необходимо выполнить `vault operator unseal`, так как unseal keys не хранятся в бэкапе.

## Ключевые архитектурные решения

- **multi-source ArgoCD** — Helm chart в `demo-devops-project`, values в отдельном `gitops` репо; `ref: values` позволяет обновлять конфиги без изменения chart
- **docker save/load в CI** — образ, прошедший Trivy scan, является тем же образом, который пушится в registry (не пересобирается)
- **Kyverno failurePolicy: Ignore** — Kyverno работает в fail-open режиме; падение admission webhook не блокирует кластер
- **NetworkPolicy default-deny** — трафик между namespace-ами запрещён по умолчанию, разрешения явно описаны
- **Vault Kubernetes auth** — поды аутентифицируются через ServiceAccount токен, статических credentials нет
- **isNaN guard в AnalysisTemplate** — защита от деления на ноль при анализе canary-пода без трафика
- **Promtail CRI pipeline** — JSON-логи Spring Boot парсятся, `level` и `traceId` поднимаются в label/структурированные поля Loki
- **Velero + MinIO** — MinIO выступает и как хранилище для Spark, и как Velero backup backend; Node Agent заменяет CSI snapshots для `local-path`
- **Kyverno в конце установки** — политики в Enforce-режиме применяются к новым подам; на уже запущенные влияют только при пересоздании, что позволяет постепенно мигрировать workload-ы

## Масштабирование при высокой нагрузке

Проект рассчитан на single-node k3s, но каждый компонент можно масштабировать независимо. Ниже — практические шаги для каждого уровня.

### Приложение

HPA уже настроен в Helm chart (`hpa.yaml`). Для увеличения диапазона:

```yaml
# gitops/environments/prod/demo-devops-app/values.yaml
hpa:
  minReplicas: 3
  maxReplicas: 10
  targetCPUUtilizationPercentage: 60
```

При горизонтальном масштабировании убедитесь, что `PodDisruptionBudget` (`pdb.yaml`) не блокирует rolling update (по умолчанию `maxUnavailable: 1`).

### Ingress Controller

```bash
helm upgrade ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx \
  --set controller.replicaCount=2 \
  --set controller.resources.requests.cpu=200m \
  --set controller.resources.requests.memory=256Mi
```

### OTel Collector

Одна реплика — SPOF для трейсов и метрик. Для HA нужна балансировка spans одного trace на один коллектор:

```yaml
# monitoring/otel-collector/deployment.yaml
spec:
  replicas: 2

# В конфиге экспортёра трейсов добавить load_balancing exporter вместо прямого otlp:
exporters:
  loadbalancing:
    protocol:
      otlp:
        tls:
          insecure: true
    resolver:
      k8s:
        service: otel-collector.monitoring
```

### Loki (логи)

По умолчанию развёртывается в режиме `SingleBinary` (один процесс). При росте объёма логов переключиться на `SimpleScalable`:

```yaml
# monitoring/loki/values.yaml
deploymentMode: SimpleScalable

read:
  replicas: 2
write:
  replicas: 2
backend:
  replicas: 1

# Для хранения потребуется S3-совместимый backend вместо local-path PV:
storage:
  type: s3
  s3:
    endpoint: http://minio.storage.svc.cluster.local:9000
    bucketnames: loki-chunks
    accessKeyId: ${MINIO_ACCESS_KEY}
    secretAccessKey: ${MINIO_SECRET_KEY}
    s3ForcePathStyle: true
    insecure: true
```

### Tempo (трейсы)

```yaml
# monitoring/tempo/values.yaml
tempo:
  replicas: 2
  storage:
    trace:
      backend: s3
      s3:
        bucket: tempo-traces
        endpoint: minio.storage.svc.cluster.local:9000
        access_key: ${MINIO_ACCESS_KEY}
        secret_key: ${MINIO_SECRET_KEY}
        insecure: true
```

### Prometheus + Mimir (метрики)

Prometheus на больших объёмах (`>1M series`) масштабируется через sharding:

```yaml
# monitoring/kube-prometheus-stack/values.yaml
prometheus:
  prometheusSpec:
    shards: 2              # горизонтальный sharding scrape-задач
    retention: 2h          # короткий retention — данные уходят в Mimir
    remoteWrite:
      - url: http://mimir.monitoring.svc.cluster.local:9009/api/v1/push
```

Mimir при этом берёт на себя долгосрочное хранение и отвечает на range queries из Grafana.

### Vault (секреты)

Vault уже настроен в Raft HA-режиме (`vault/vault-production.yaml`). Для добавления узлов:

```bash
# Добавить второй узел в Raft-кластер
kubectl exec -n vault vault-1 -- vault operator raft join http://vault-0.vault-internal:8200
kubectl exec -n vault vault-1 -- vault operator unseal <unseal-key>
```

Для production рекомендуется минимум 3 узла (quorum = 2).

### MinIO (объектное хранилище)

Single-node MinIO не допускает потери диска. Для Distributed MinIO потребуется минимум 4 узла:

```bash
# Заменить single-node deployment на Distributed MinIO через Helm
helm upgrade --install minio minio/minio \
  --namespace storage \
  --set mode=distributed \
  --set replicas=4 \
  --set persistence.size=50Gi
```

### Spark

Тюнинг ресурсов executor-ов для больших датасетов:

```yaml
# spark/spark-job-k8s.yaml
args:
  - "--conf"
  - "spark.executor.instances=4"
  - "--conf"
  - "spark.executor.memory=2g"
  - "--conf"
  - "spark.executor.cores=2"
  - "--conf"
  - "spark.sql.shuffle.partitions=200"
```

### Ориентировочные требования по уровням нагрузки

| Уровень | RPS | Реплики app | Loki | OTel | Узлов k8s |
|---|---|---|---|---|---|
| Demo (текущий) | < 50 | 1–3 | SingleBinary | 1 реплика | 1 |
| Small prod | 50–500 | 3–5 | SingleBinary + S3 | 2 реплики | 3 |
| Medium prod | 500–5000 | 5–10 | SimpleScalable | 2–3 реплики | 5+ |
| Large prod | > 5000 | 10+ | Distributed | Gateway + collectors | 10+ |

## Known Limitations

Проект создан как учебно-эталонный. Перед использованием в реальном production необходимо учесть:

| Ограничение | Описание | Что сделать |
|---|---|---|
| Single-node кластер | k3s на одной VM — нет HA control plane | Перейти на HA k3s (3+ server nodes) или managed Kubernetes |
| local-path PV | Нет репликации данных между нодами | Использовать distributed storage: Longhorn, Rook/Ceph, или cloud PV |
| Один CI-инструмент | В репо три CI-системы для демонстрации знаний | В production выбрать одну, остальные удалить |
| Velero backup локально | Velero пишет в MinIO на той же ноде | Настроить S3-endpoint во внешнем объектном хранилище (AWS S3, cloud.ru S3) |
| Retention логов 7 дней | Может быть недостаточно для security/compliance | Увеличить до 30-90 дней или настроить архивирование в cold storage |
| OTel Collector — 1 реплика | Single point of failure для трейсов и метрик | Масштабировать до 2+ реплик с балансировкой |
| Kyverno failurePolicy: Ignore | Fail-open: при падении Kyverno политики не применяются | Переключить на `Fail` после стабилизации, с PodDisruptionBudget для Kyverno |
| Нет image signing | Trivy сканирует, но подлинность образа не гарантируется | Добавить Cosign + Kyverno policy `verify-image` |
| DR-план не протестирован в production | Процедура восстановления описана, но реальный failover не проверялся | Провести учения: velero restore на чистом кластере, зафиксировать RTO/RPO |
