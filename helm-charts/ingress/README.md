# Portable ingress with Traefik v3

Traefik is the ingress controller for this cloud-agnostic architecture. Argo Rollouts adjusts a TraefikService's backend weights; an IngressRoute sends incoming HTTP requests to that weighted service. There is no service mesh requirement. Standard Kubernetes networking and Helm work on conformant managed or self-managed clusters.

## Install

Install the [monitoring stack](../observability/) first for its ServiceMonitor CRD. Check the current cluster context and choose a compatible Traefik v3 chart version.

```bash
kubectl config current-context
helm repo add traefik https://traefik.github.io/charts
helm repo update
helm search repo traefik/traefik --versions
: "${TRAEFIK_CHART_VERSION:?Set a compatible Traefik v3 chart version}"
helm upgrade --install traefik traefik/traefik \
  -n ingress-system --create-namespace --version "$TRAEFIK_CHART_VERSION" \
  --set service.type=ClusterIP \
  --set providers.kubernetesCRD.enabled=true \
  --set metrics.prometheus.addServicesLabels=true \
  --set metrics.prometheus.service.enabled=true \
  --set metrics.prometheus.serviceMonitor.enabled=true \
  --set metrics.prometheus.serviceMonitor.additionalLabels.release=monitoring \
  --wait
kubectl -n ingress-system get pods,svc,servicemonitors
kubectl get crd traefikservices.traefik.io ingressroutes.traefik.io
```

ClusterIP avoids requiring a provider load balancer. For public access use a suitable LoadBalancer, NodePort or external reverse proxy with DNS, TLS and network controls. LoadBalancer integration depends on the cluster provider; on bare metal a separate implementation may be required. If Traefik is already installed (for example by k3s), configure that instance instead of creating conflicting ingress controllers. Ensure Argo Rollouts supports Traefik v3 and has permissions to update TraefikServices.

## Demo

After bootstrapping production, port-forward the ingress service and send requests through its configured host:

```bash
kubectl -n ingress-system port-forward svc/traefik 8080:80
# In another terminal:
curl -H 'Host: demo.example.test' http://localhost:8080/
```

The default host is an example, not a public DNS record. Generate sufficient continuous traffic for the canary analysis at each weight. Check Prometheus for separate stable and canary service labels, then validate the query in the chart. The first deployment creates the baseline; later changes trigger canary traffic shifting. This configuration uses HTTP for local demonstration; terminate TLS for real public traffic. The charts have not been live-tested.

References: [Traefik and Argo Rollouts](https://argo-rollouts.readthedocs.io/en/latest/features/traffic-management/traefik/), [Traefik Helm chart](https://github.com/traefik/traefik-helm-chart).
