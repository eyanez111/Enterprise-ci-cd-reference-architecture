# GitOps Bootstrap Helm Chart

Creates one Argo CD AppProject and ApplicationSet per enabled environment. ApplicationSets generate Applications for each listed service. The same application chart is rendered using environment-specific files in this repository.

## Install prerequisites

Use a demo Kubernetes cluster and check the current context. Install official Argo CD and Argo Rollouts charts. Select and pin chart versions compatible with the cluster before a reproducible deployment.

```bash
kubectl config current-context
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update
helm search repo argo/argo-cd --versions
helm search repo argo/argo-rollouts --versions
# Set these to compatible versions from the preceding commands.
: "${ARGO_CD_VERSION:?Set a compatible Argo CD chart version}"
: "${ROLLOUTS_VERSION:?Set a compatible Argo Rollouts chart version}"
helm upgrade --install argocd argo/argo-cd -n argocd --create-namespace --version "$ARGO_CD_VERSION" --wait
helm upgrade --install argo-rollouts argo/argo-rollouts -n argo-rollouts --create-namespace --version "$ROLLOUTS_VERSION" --wait
```

Install Istio and observability before enabling production; see the [observability guide](../observability/). Use the official Istio installation instructions (https://istio.io/latest/docs/setup/install/helm/) and label the production namespace for injection before creating workloads. For a minimal first run, disable production.

```bash
helm lint helm-charts/gitops-bootstrap
helm template portfolio helm-charts/gitops-bootstrap -n argocd
helm upgrade --install portfolio helm-charts/gitops-bootstrap -n argocd --set environments.production.enabled=false
kubectl -n argocd get appprojects,applicationsets,applications
```

Once Istio and monitoring are ready, enable production by upgrading without that override. Argo CD needs access to the repository and destination clusters. Default settings are a single-cluster interview demo; use separate Argo CD installations, credentials and enabled environment sets for a production-grade model. Set destination server addresses for registered remote clusters. Automated prune is disabled by default; review before enabling. Controller-managed service selectors and route weights are ignored so Argo CD does not fight rollouts.

## Promotion contract

GitHub Actions updates only image.repository and image.digest in the corresponding environment values.yaml file: sandbox (15), staging (20), production (27), or restores the previous production digest (30). Never rebuild between environments. The full workflow, image build, tests, post-deployment checks and conditional rollback are still to be implemented. Avoid concurrent releases to the same environment and restrict production Git write permissions.
