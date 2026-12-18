# Enterprise CI/CD Reference Architecture

**Reference CI/CD Architectural Model** · DevSecOps · GitOps · Progressive Delivery

A technology-agnostic architectural pattern, illustrated with a portable Kubernetes toolchain, for delivering software securely, reliably and efficiently from code merge to production.

Designed around a simple principle: **build once, promote the same immutable image, validate continuously and recover safely.**

## Reusable Helm charts for your platform

Want to adopt this architecture in your own engineering platform? Explore the [Helm Charts for All Resources](./helm-charts/) directory, which contains starter Kubernetes deployment and GitOps bootstrap templates for progressive delivery, autoscaling, health checks and recovery integration. The goal is to let teams configure their own container images and environment-specific values rather than recreate deployment manifests for every service.

**Portfolio implementation:** [Application chart](./helm-charts/application/), [GitOps bootstrap chart](./helm-charts/gitops-bootstrap/), [environment values](./gitops/environments/), and [Prometheus and Grafana installation](./helm-charts/observability/) provide a budget-friendly starting point. GHCR is planned for application images. The commercial scanning and observability tools below are optional enterprise equivalents; the portable demo uses GHCR, Prometheus/Grafana and can use Trivy for scanning. Charts require validation in a Kubernetes cluster; the complete release automation is not yet implemented.

## Cloud-agnostic deployment

The reference architecture runs on any compatible Kubernetes cluster with the required controllers and resources: DigitalOcean Kubernetes, self-managed Kubernetes on Hetzner, AWS EKS, or local kind/k3s/Minikube. No cloud-specific Kubernetes API, IAM integration, or load balancer is required by the application and GitOps charts. Infrastructure provisioning, storage classes, external load balancers, DNS and identity integrations can be adapted independently to the target platform. A local port-forward works without a paid load balancer.

The default ingress is Traefik v3, with weighted traffic managed by Argo Rollouts. See the [portable ingress installation](./helm-charts/ingress/) and [Prometheus/Grafana guide](./helm-charts/observability/).

Start with the [low-cost RKE2, Rancher and Argo CD lab on Hetzner](./hetzner-rke2/). The guide walks through creating a project token, provisioning three CX23 nodes and a public Hetzner LB11 with Terraform, signing in to Rancher and Argo CD and deleting the lab when you finish.

### Hetzner lab traffic flow

```mermaid
flowchart TD
  PC["Local computer"] -->|HTTPS 443| LB["Public Hetzner LB11"]
  subgraph Cluster["Three CX23 nodes · private network"]
    S["Node 1 · RKE2 control plane + embedded etcd"]
    W1["Node 2 · worker 1 + Traefik"]
    W2["Node 3 · worker 2 + Traefik"]
    W1 -.->|Private API| S
    W2 -.->|Private API| S
    W1 --> R["Rancher Service"]
    W2 --> R
    R --> P["One Rancher pod on either worker"]
    W1 --> A["Argo CD Service"]
    W2 --> A
    A --> D["Argo CD server and GitOps controllers"]
  end
  LB -->|Private TCP 443| W1
  LB -->|Private TCP 443| W2
```

## Technology stack

![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-2088FF?style=flat-square&logo=githubactions&logoColor=white)
![SonarQube](https://img.shields.io/badge/SonarQube-4E9BCD?style=flat-square&logo=sonarqube&logoColor=white)
![Jest](https://img.shields.io/badge/Jest-C21325?style=flat-square&logo=jest&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=flat-square&logo=docker&logoColor=white)
![JFrog](https://img.shields.io/badge/JFrog%20Artifactory%20%2F%20Xray-41BF47?style=flat-square&logo=jfrog&logoColor=white)
![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?style=flat-square&logo=kubernetes&logoColor=white)
![Helm](https://img.shields.io/badge/Helm-0F1689?style=flat-square&logo=helm&logoColor=white)
![Argo CD](https://img.shields.io/badge/Argo%20CD-EF7B4D?style=flat-square&logo=argo&logoColor=white)
![Argo Rollouts](https://img.shields.io/badge/Argo%20Rollouts-EF7B4D?style=flat-square&logo=argo&logoColor=white)
![Traefik](https://img.shields.io/badge/Traefik-24A1C1?style=flat-square&logo=traefikproxy&logoColor=white)
![Playwright](https://img.shields.io/badge/Playwright-2EAD33?style=flat-square)
![k6](https://img.shields.io/badge/k6-7D64FF?style=flat-square&logo=k6&logoColor=white)
![Datadog](https://img.shields.io/badge/Datadog-632CA6?style=flat-square&logo=datadog&logoColor=white)
![Snyk](https://img.shields.io/badge/Snyk-4C4A73?style=flat-square&logo=snyk&logoColor=white)

## Architecture at a glance — all 30 steps

Each numbered box is a distinct pipeline activity. The approved pull request and its required checks are prerequisites, not part of the 30-step post-merge release pipeline.

```mermaid
flowchart TB
    PR["Approved PR + required checks<br/>Merge to main"]

    subgraph C1["CI · 01–04 · Prepare and analyze"]
        direction LR
        S01["01 · Code checkout<br/>GitHub Actions"] --> S02["02 · Install dependencies<br/>npm / Artifactory"]
        S02 --> S03["03 · Application build<br/>TypeScript / npm"]
        S03 --> S04["04 · Static code analysis<br/>SonarQube"]
    end

    subgraph C2["CI · 05–09 · Quality and security"]
        direction LR
        S05["05 · Unit testing<br/>Jest"] --> S06["06 · Integration testing<br/>Jest / Testcontainers"]
        S06 --> S07["07 · Code coverage<br/>Jest / SonarQube"]
        S07 --> S08["08 · Code security scanning<br/>Datadog"]
        S08 --> S09["09 · IaC security scanning<br/>Datadog"]
    end

    subgraph C3["CI · 10–14 · Build and govern the artifact"]
        direction LR
        S10["10 · Container image build<br/>Docker / BuildKit"] --> S11["11 · Container image scan<br/>Datadog"]
        S11 --> S12["12 · Image versioning<br/>GitHub Actions"]
        S12 --> S13["13 · Publish image<br/>JFrog Artifactory"]
        S13 --> S14["14 · Artifact policy gate<br/>JFrog Xray"]
    end

    subgraph SB["Sandbox · 15–19 · Non-production Argo CD / Kubernetes"]
        direction LR
        S15["15 · GitOps deployment<br/>GitHub Actions / Argo CD / Helm"] --> S16["16 · Post-deployment validation<br/>Argo CD CLI"]
        S16 --> S17["17 · Smoke testing<br/>Playwright"]
        S17 --> S18["18 · Deployed integration tests<br/>Playwright API"]
        S18 --> S19["19 · End-to-end testing<br/>Playwright"]
    end

    subgraph ST1["Staging · 20–23 · Non-production Argo CD / Kubernetes"]
        direction LR
        S20["20 · Staging promotion<br/>GitHub Actions / Argo CD"] --> S21["21 · Post-deployment validation<br/>Argo CD CLI"]
        S21 --> S22["22 · Smoke testing<br/>Playwright"]
        S22 --> S23["23 · Regression testing<br/>Playwright"]
    end

    subgraph ST2["Staging · 24–26 · Performance and live security"]
        direction LR
        S24["24 · Load testing<br/>k6 / Datadog"] --> S25["25 · Stress testing<br/>k6 / Datadog"]
        S25 --> S26["26 · DAST<br/>Snyk API & Web / ZAP"]
    end

    subgraph PD["Production · 27–30 · Isolated Argo CD / Kubernetes"]
        direction LR
        S27["27 · Production promotion<br/>GitHub Actions / Argo CD"] --> S28["28 · Progressive canary<br/>Argo Rollouts / Traefik / Prometheus"]
        S28 -->|Canary passes| S29["29 · Post-deployment validation<br/>Argo CD / Rollouts / Datadog"]
        S29 -->|All required gates pass| OK["Stable release"]
        S28 -->|Canary fails| S30["30 · Conditional rollback<br/>Restore known-good digest in Git"]
        S29 -->|Validation fails| S30
        S30 --> REC["Verify recovery"]
    end

    PR --> C1
    C1 --> C2
    C2 --> C3
    C3 -->|Xray policy passes| SB
    SB -->|All sandbox gates pass| ST1
    ST1 --> ST2
    ST2 -->|All staging gates pass| PD

    classDef ci fill:#e8f1fb,stroke:#3973ac,color:#152c47
    classDef sb fill:#e7f5ef,stroke:#34845e,color:#153d2b
    classDef st fill:#fff4dc,stroke:#b18426,color:#49330e
    classDef prod fill:#eee9fb,stroke:#7655ad,color:#33204e
    classDef recovery fill:#fce8e6,stroke:#b34c43,color:#5d201b
    class S01,S02,S03,S04,S05,S06,S07,S08,S09,S10,S11,S12,S13,S14 ci
    class S15,S16,S17,S18,S19 sb
    class S20,S21,S22,S23,S24,S25,S26 st
    class S27,S28,S29 prod
    class S30,REC recovery
```

**Gate policy:** every mandatory check must pass before continuing or promoting. A pre-production failure stops the pipeline and notifies the responsible team. Production failures trigger conditional recovery. The same immutable image digest is promoted through sandbox, staging and production.

GitHub Actions orchestrates the release and updates environment-specific Helm values in Git. Argo CD reconciles those changes into Kubernetes; Kubernetes pulls the approved image from Artifactory. Promotion requires every mandatory gate to pass. Production and non-production use independent Argo CD instances and credentials.

## The 30-step delivery model

### 1. Continuous integration — build and secure

| Step | Activity | Technology |
| --- | --- | --- |
| 01 | Check out the exact merged revision | GitHub Actions |
| 02 | Install locked dependencies | npm / Artifactory |
| 03 | Build the application | TypeScript / npm |
| 04 | Static code analysis | SonarQube |
| 05 | Unit tests | Jest |
| 06 | Integration tests | Jest / Testcontainers |
| 07 | Coverage and quality gate | Jest / SonarQube |
| 08 | SAST, SCA and secret scanning | Datadog Code Security |
| 09 | Infrastructure as code scanning | Datadog IaC Security |
| 10 | Build container image | Docker / BuildKit |
| 11 | Container vulnerability scanning | Datadog |
| 12 | Version and record image digest | GitHub Actions |
| 13 | Publish approved image | JFrog Artifactory |
| 14 | Enterprise artifact policy gate | JFrog Xray |

### 2. Sandbox — validate essential behavior

| Step | Activity | Technology |
| --- | --- | --- |
| 15 | GitOps deployment | GitHub Actions / Argo CD / Helm |
| 16 | Verify expected revision, sync and health | Argo CD CLI |
| 17 | Smoke tests | Playwright |
| 18 | Deployed integration tests | Playwright API |
| 19 | End-to-end critical workflows | Playwright |

### 3. Staging — prove production readiness

| Step | Activity | Technology |
| --- | --- | --- |
| 20 | Promote the same image digest | GitHub Actions / Argo CD |
| 21 | Post-deployment health validation | Argo CD CLI |
| 22 | Smoke tests | Playwright |
| 23 | Regression tests | Playwright |
| 24 | Load testing | k6 / Datadog |
| 25 | Stress and recovery testing | k6 / Datadog |
| 26 | Dynamic application security testing (DAST) | Snyk API & Web / ZAP |

### 4. Production — release progressively

| Step | Activity | Technology |
| --- | --- | --- |
| 27 | Promote approved digest through isolated GitOps | GitHub Actions / Argo CD |
| 28 | Canary deployment and automated analysis | Argo Rollouts / Traefik / Prometheus |
| 29 | Post-deployment health validation | GitHub Actions / Argo Rollouts / Datadog |
| 30 | Conditional rollback and GitOps reconciliation | GitHub Actions / Argo Rollouts |

## Progressive delivery and recovery

```mermaid
flowchart LR
    A["10%"] --> B["25%"] --> C["50%"] --> D["90%"] --> E["100%"] --> F["Bake & promote"]
```

- Analyze latency, error rates and service health at every canary stage.
- For critical services, an example policy is a three-hour active bake before final promotion. Keep stable capacity available during that window.
- On failed analysis, Argo Rollouts aborts the canary and returns traffic to the stable version. GitHub Actions reconciles Git to the known-good image digest and verifies recovery.
- A configurable 10–20 minute post-deployment health check complements the rollout analysis; a release is not final until all required gates and the active bake have passed.
- Continuous monitoring remains active after release. Later failures require a separately triggered recovery process, with release-identity and data-compatibility checks.

Traffic weights, thresholds, observation windows and the traffic router are configurable examples, not universal requirements.

## Architectural principles

- **Build once, deploy many:** promote the identical immutable image digest across environments.
- **Security by design:** fail closed at mandatory security and quality gates; use short-lived credentials and least privilege.
- **Git as the source of truth:** auditable promotion and recovery, with separate production access.
- **Automated quality:** establish required PR checks before merge; repeat release-critical validation against the merged revision. Evaluate coverage-dependent gates after coverage is available.
- **Operational readiness:** define service-specific SLOs, capacity, performance and recovery criteria; use backward-compatible database migrations and tested recovery procedures.
- **Developer experience:** standardize delivery workflows while enabling teams to own their services.

## Measuring business value

| Objective | Example metrics |
| --- | --- |
| Delivery efficiency | Deployment frequency, change lead time |
| Reliability | SLO attainment, change failure rate, failed deployment recovery time |
| Security | Vulnerability remediation time, policy compliance |
| Cost efficiency | Cloud cost per service or workload |
| Developer experience | Pipeline duration, manual intervention, developer feedback |

## About

An architectural reference model developed from professional engineering experience and ongoing study. It describes a proposed, configurable design, not a claim that every component has been deployed together in production. No employer-specific configurations, credentials or proprietary code are included.

**Francisco Yañez · December 2026**
