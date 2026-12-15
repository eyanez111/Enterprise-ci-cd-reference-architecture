# Helm Charts for All Resources

This directory will contain reusable Helm charts for the enterprise CI/CD reference architecture.

## Planned application chart

- Kubernetes Deployment or Argo Rollouts Rollout, selected by deployment strategy.
- Stable and canary Services, optional Ingress, autoscaling, health probes, and resource requests and limits.
- Optional Datadog analysis templates for progressive delivery.
- Configurable container images from GitHub Container Registry (GHCR), preferably pinned by digest.
- Environment-specific values for sandbox, staging, and production, consumed by Argo CD from the GitOps configuration.

Cluster-wide prerequisites, including Argo CD, Argo Rollouts, their CRDs, and cloud infrastructure, are managed separately from application releases.

Status: initial directory; chart templates and validation are not yet implemented.
