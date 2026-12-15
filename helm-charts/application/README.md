# Application Helm Chart

One chart for many stateless services. The initial demo uses public nginx; the actual frontend/backend images are intentionally not built yet. Supports rolling deployments and Argo Rollouts canaries, optional Traefik weighted ingress routing and Prometheus health analysis, Services, probes, resource limits, HPA and rolling-only Ingress. Blue-green and production security hardening are future extensions.

```bash
helm lint helm-charts/application
helm template sandbox-demo helm-charts/application -n sandbox -f gitops/environments/sandbox/values.yaml
helm template production-demo helm-charts/application -n production -f gitops/environments/production/values.yaml
```

Set image.repository to your GHCR repository and image.digest to sha256:... after publishing. A nonempty digest takes precedence over tag. Use distinct release names and values per service. For custom release names update the inline analysis template references in the canary steps to match the release name plus -canary-health.

Production prerequisites: Argo Rollouts CRDs/controller, Traefik v3 with its Kubernetes CRD provider, Prometheus scraping Traefik service metrics, and demo traffic routed through the IngressRoute host. See the [ingress guide](../ingress/) for a local port-forward and Host header example. Send requests through Traefik, not directly to the stable Service. Verify the actual Prometheus service labels and override deployment.canary.analysis.serviceLabelRegex if needed. HPA requires metrics-server. Private images require pull credentials (not provided). Never store secrets in Git.

The first Rollout revision establishes the stable baseline; later image changes exercise the canary. No traffic or missing metrics must not pass the example health gates. Tune request count, success threshold, observation periods and query labels to the service. Add latency and availability checks for a real SLO policy. Step 29 is a separate post-rollout check and step 30 Git reconciliation must be orchestrated by GitHub Actions; not implemented in this chart. Rollback after stable pods scale down may require recreation. The supplied 20-minute scale-down delay is an example; tune it to exceed the validation window and verify controller behavior.

Do not change an existing release from Deployment to Rollout without an explicit migration plan.

References: [Argo Rollouts Traefik](https://argo-rollouts.readthedocs.io/en/latest/features/traffic-management/traefik/) and [Analysis](https://argoproj.github.io/argo-rollouts/features/analysis/).
