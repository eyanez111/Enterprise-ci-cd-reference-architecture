# Observability: Prometheus and Grafana

Free, open-source tooling for the portfolio implementation instead of a Datadog subscription. Use the official community kube-prometheus-stack chart; no custom monitoring installation chart is required. Cloud compute/storage may still cost money; use kind or Minikube locally for a low-cost interview demo.

## 1. Check prerequisites

```bash
kubectl config current-context
kubectl get nodes
helm version
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm search repo prometheus-community/kube-prometheus-stack --versions
```

Choose and set a compatible chart version from the search output. Review the chart's Kubernetes requirements.

## 2. Install the monitoring stack

```bash
: "${MONITORING_CHART_VERSION:?Set a compatible chart version}"
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace \
  --version "$MONITORING_CHART_VERSION" \
  --set grafana.service.type=ClusterIP \
  --set prometheus.prometheusSpec.retention=2d \
  --set prometheus.prometheusSpec.retentionSize=2GB \
  --wait --timeout 10m
kubectl -n monitoring get pods,svc
```

Includes Prometheus, Grafana, Alertmanager, kube-state-metrics and node exporter. The short retention and default ephemeral storage are demo settings; production needs persistent storage, backups, access control and capacity planning.

## 3. Open Grafana and Prometheus

In separate terminals:

```bash
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
```

Grafana: http://localhost:3000 (user admin). Get the generated password locally, never commit it:

```bash
kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 --decode; echo
```

Prometheus: http://localhost:9090. If names differ, inspect kubectl get svc. Explore built-in Kubernetes dashboards and query up in Prometheus.

## 4. Collect Traefik ingress metrics

Follow the [Traefik installation guide](../ingress/) to enable its Prometheus service metrics and ServiceMonitor. Confirm Prometheus discovers the Traefik scrape target. Send demo requests through the ingress, then query:

```promql
sum by (service, code) (rate(traefik_service_requests_total[2m]))
```

The canary gate uses the leaf backend service label, not the aggregate weighted service. Confirm the actual canary service label in your installed Traefik release; set deployment.canary.analysis.serviceLabelRegex in the production values if the default does not match. Ensure stable and canary traffic are distinguishable. Missing metrics or insufficient traffic fail the example analysis; do not bypass that gate to fix monitoring.

## 5. Canary and recovery demo

The application chart includes Prometheus-backed AnalysisTemplates for request volume and successful responses. The production values reference the analysis at each traffic stage. Grafana can visualize error rates, latency, request volume and Kubernetes resource utilization. Configure additional service-level latency and availability gates for a complete implementation; dashboards alone do not enforce gates.

- Step 28: Argo Rollouts queries Prometheus and aborts on failed analysis.
- Step 29: the intended GitHub Actions workflow checks final rollout, Argo CD health and Prometheus service metrics.
- Step 30: the intended recovery workflow restores the known-good digest in Git and verifies recovery.

Generate controlled demo traffic; a baseline nginx deployment will not intentionally fail until we build the fault-injection application. No live test or full release workflow is claimed.

## 6. Remove the demo stack

```bash
helm uninstall monitoring -n monitoring
```

Remove separately created PodMonitors if appropriate. Do not delete shared CRDs or namespaces from a cluster used by other teams.

References: [kube-prometheus-stack](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack), [Traefik metrics](https://doc.traefik.io/traefik/reference/install-configuration/observability/metrics/), [Argo Rollouts analysis](https://argoproj.github.io/argo-rollouts/features/analysis/).
