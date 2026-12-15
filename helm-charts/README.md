# Helm Charts for All Resources

Reusable building blocks for the enterprise CI/CD reference architecture.

- [Application](application/): Kubernetes Deployment or Argo Rollout, Services, optional Traefik weighted ingress routing, Prometheus analysis, probes, resources, autoscaling and Ingress.
- [GitOps Bootstrap](gitops-bootstrap/): AppProjects and ApplicationSets for sandbox, staging and production.
- [Ingress](ingress/): portable Traefik installation and weighted traffic routing.
- [Observability](observability/): step-by-step Helm installation of Prometheus and Grafana using the official community chart (no Datadog subscription).

[Environment values](../gitops/environments/) are the GitOps promotion targets. The demo uses a public nginx image until our application images are built and published to GHCR. The enterprise design retains the commercial toolchain as a reference; the budget-friendly implementation substitutes Prometheus/Grafana and plans GHCR for artifacts.

Initial templates and sample values are provided. Run Helm lint, template and cluster smoke tests before relying on them; the full 30-step GitHub Actions workflow is not yet implemented. Official third-party charts and cluster infrastructure remain separate.
