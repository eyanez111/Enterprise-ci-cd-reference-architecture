# Observability: Prometheus and Grafana

Free, open-source tooling for the portfolio implementation instead of a Datadog subscription. Use the official community kube-prometheus-stack chart; no custom monitoring installation chart is required. AWS compute/storage may still cost money; use kind or Minikube locally for a low-cost interview demo.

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

## 4. Collect Istio application traffic metrics

Istio must be installed with telemetry enabled. Enable injection in the demo production namespace before deploying applications. The standard Kubernetes monitoring stack does not automatically scrape every Istio sidecar; create the following example PodMonitor after checking that the proxy exposes its metrics port and that the Prometheus podMonitorSelector matches the release label. Adjust to the installed mesh version.

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PodMonitor
metadata:
  name: istio-sidecars
  namespace: monitoring
  labels:
    release: monitoring
spec:
  namespaceSelector:
    matchNames: [production]
  selector:
    matchExpressions:
      - key: security.istio.io/tlsMode
        operator: In
        values: [istio]
  podMetricsEndpoints:
    - port: http-envoy-prom
      path: /stats/prometheus
      interval: 15s
```

Save as istio-podmonitor.yaml and apply with kubectl apply -f istio-podmonitor.yaml. Check targets in Prometheus and query istio_requests_total while generating traffic through the mesh VirtualService. If absent, inspect proxy port names, scrape targets, telemetry settings, labels and network policy before enabling analysis. Avoid duplicate scraping if another Istio integration already exists.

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

References: [kube-prometheus-stack](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack), [Istio Prometheus integration](https://istio.io/latest/docs/ops/integrations/prometheus/), [Argo Rollouts analysis](https://argoproj.github.io/argo-rollouts/features/analysis/).
