# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Application commands

All app commands run from the `app/` directory.

```bash
# Build (skip tests)
cd app && mvn package -DskipTests -B

# Build + run all tests
cd app && mvn verify -B

# Run a single test class
cd app && mvn test -Dtest=AppControllerTest -B

# SonarQube analysis (requires SONAR_TOKEN env var)
cd app && mvn sonar:sonar -Dsonar.host.url=$SONAR_URL

# Local dev stack (app + Grafana + Prometheus + Loki + Tempo + Vault)
docker compose up -d
```

## Infrastructure deployment order

Order matters. Kyverno always goes last — its Enforce policies block non-compliant pods on creation, not retroactively.

```bash
bash scripts/check-config.sh          # verify no YOUR_* placeholders remain
bash cert-manager/install.sh          # nginx-ingress + cert-manager + ClusterIssuers
bash vault/setup.sh                   # Vault Kubernetes auth + policies + roles
bash monitoring/deploy.sh             # Prometheus + Loki + Mimir + Tempo + OTel Collector
kubectl apply -f spark/minio.yaml     # MinIO (S3 backend for Spark and Velero)
bash velero/install.sh                # Velero backup with MinIO backend
helm upgrade --install argo-rollouts argo-rollouts/argo-rollouts \
  --namespace argo-rollouts --create-namespace -f argo-rollouts/values.yaml
kubectl apply -f gitops/apps/app-of-apps.yaml   # ArgoCD bootstrap (one-time)
kubectl apply -f network-policies/              # NetworkPolicy per namespace
bash kyverno/install.sh                         # LAST: admission policies
```

## Architecture

### Delivery flow

```
git push → CI (build → test → trivy scan → docker push → update gitops/environments/*/values.yaml)
        → ArgoCD detects gitops change
        → Argo Rollouts canary: 20% → analysis → 50% → manual approval (prod) → 100%
        → auto-rollback if AnalysisRun fails (error_rate > 5% or P99 > 500ms)
```

### ArgoCD multi-source pattern

`gitops/apps/app-of-apps.yaml` manages child Applications. Each child Application uses **two sources**:
- Source 1: Helm chart from `helm/demo-devops-app/`
- Source 2: environment-specific `values.yaml` from `gitops/environments/<env>/demo-devops-app/` via `ref: values`

This lets you update environment config without touching the chart.

### Helm chart: two deployment modes

`helm/demo-devops-app/templates/` contains both `deployment.yaml` and `rollout.yaml`. They are mutually exclusive via `rollout.enabled`:
- `rollout.enabled: false` → standard Deployment + HPA
- `rollout.enabled: true` → Argo Rollouts Rollout resource + HPA targeting the Rollout

The `analysis-template.yaml` includes an `isNaN` guard to prevent division-by-zero when a canary pod has received no traffic yet.

### Secrets flow

Vault KV v2 (`secret/data/demo-devops-app/config`) → ESO `ExternalSecret` → K8s `Secret` → `envFrom` in pod.

The `SecretStore` uses Kubernetes token auth (ServiceAccount `demo-devops-app`), not static credentials. The ESO resources live inside the Helm chart (`templates/external-secret.yaml`), toggled by `externalSecrets.enabled`.

### Observability pipeline

The app exports OTLP directly to OTel Collector (`otel-collector.monitoring.svc.cluster.local:4317`). OTel Collector fans out:
- **Traces** → Tempo
- **Metrics** → Mimir (remote write) and Prometheus (scrape via ServiceMonitor on `/actuator/prometheus`)
- **Logs** → Loki via Promtail (DaemonSet, CRI pipeline that parses JSON and promotes `traceId` + `level` to structured fields)

Grafana is configured with `derivedFields` so clicking a `traceId` in Loki opens the trace in Tempo, and Tempo links back to correlated Loki logs.

### Kyverno policy scope

`disallow-privileged` is a `ClusterPolicy` covering the whole cluster (excluding `kube-system`). All other policies target `demo-*` namespaces. `failurePolicy: Ignore` is intentional — fail-open prevents the admission webhook from blocking the cluster if Kyverno itself is down.

## Key conventions

- **`YOUR_*` placeholders** must be replaced before any deploy. Run `bash scripts/check-config.sh` to verify. The placeholders are: `YOUR_REGISTRY`, `YOUR_APP_REPO`, `YOUR_GITOPS_REPO`, `YOUR_DOMAIN`, `YOUR_EMAIL`, `YOUR_GRAFANA_PASSWORD`, `YOUR_SONAR_URL`, `YOUR_CI_GIT_EMAIL`, `YOUR_WIKI_URL`.
- **CI image artifact pattern**: CI builds the image once, saves it as `image.tar`, runs Trivy on the tar, then loads and pushes the same tar. Never rebuild after scan.
- **Spark deploy mode**: always `--deploy-mode client` — cluster mode doesn't support ConfigMap volume mounts needed by the job.
- **SSH key for VM**: `~/.ssh/termius_key` (not `vm_key.pem`).
