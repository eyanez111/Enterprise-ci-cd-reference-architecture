# Enterprise CI/CD Reference Architecture

**Reference CI/CD Architectural Model** · DevSecOps · GitOps · Progressive Delivery

A technology-agnostic architectural pattern, illustrated with a practical AWS and Kubernetes toolchain, for delivering software securely, reliably and efficiently from code merge to production.

Designed around a simple principle: **build once, promote the same immutable image, validate continuously and recover safely.**

## Technology stack

![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-2088FF?style=flat-square&logo=githubactions&logoColor=white)
![SonarQube](https://img.shields.io/badge/SonarQube-4E9BCD?style=flat-square&logo=sonarqube&logoColor=white)
![Jest](https://img.shields.io/badge/Jest-C21325?style=flat-square&logo=jest&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=flat-square&logo=docker&logoColor=white)
![JFrog](https://img.shields.io/badge/JFrog%20Artifactory%20%2F%20Xray-41BF47?style=flat-square&logo=jfrog&logoColor=white)
![AWS EKS](https://img.shields.io/badge/AWS%20EKS-FF9900?style=flat-square&logo=amazoneks&logoColor=white)
![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?style=flat-square&logo=kubernetes&logoColor=white)
![Helm](https://img.shields.io/badge/Helm-0F1689?style=flat-square&logo=helm&logoColor=white)
![Argo CD](https://img.shields.io/badge/Argo%20CD-EF7B4D?style=flat-square&logo=argo&logoColor=white)
![Argo Rollouts](https://img.shields.io/badge/Argo%20Rollouts-EF7B4D?style=flat-square&logo=argo&logoColor=white)
![Istio](https://img.shields.io/badge/Istio-466BB0?style=flat-square&logo=istio&logoColor=white)
![Playwright](https://img.shields.io/badge/Playwright-2EAD33?style=flat-square)
![k6](https://img.shields.io/badge/k6-7D64FF?style=flat-square&logo=k6&logoColor=white)
![Datadog](https://img.shields.io/badge/Datadog-632CA6?style=flat-square&logo=datadog&logoColor=white)
![Snyk](https://img.shields.io/badge/Snyk-4C4A73?style=flat-square&logo=snyk&logoColor=white)

## Architecture at a glance

```mermaid
flowchart TD
    PR["Approved PR / required checks"] --> CI["GitHub Actions: build, test, scan"]
    CI --> REG["Artifactory: immutable image + Xray gate"]
    REG --> SB["15–19: Sandbox"]
    SB --> ST["20–26: Staging"]
    ST --> PD["27–30: Production"]
    subgraph NP["Non-production trust boundary"]
        NARGO["Argo CD: non-production"]
        SB -->|GitOps desired state| NARGO
        ST -->|GitOps desired state| NARGO
        NARGO --> NEKS["Sandbox / Staging EKS"]
    end
    subgraph PROD["Isolated production trust boundary"]
        PARGO["Argo CD: production"]
        PD -->|GitOps desired state| PARGO
        PARGO --> RO["EKS / Argo Rollouts"]
        RO --> CAN["Progressive canary"]
        CAN --> DD["Datadog health gates"]
        DD -->|Pass| OK["Stable release"]
        DD -->|Fail| AB["Abort / restore stable traffic"]
        AB --> GIT["Restore known-good digest in Git"]
        GIT --> PARGO
    end
```

GitHub Actions orchestrates the release and updates environment-specific Helm values in Git. Argo CD reconciles those changes into Kubernetes; EKS pulls the approved image from Artifactory. Promotion requires every mandatory gate to pass. Production and non-production use independent Argo CD instances and credentials.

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
| 28 | Canary deployment and automated analysis | Argo Rollouts / Istio / Datadog |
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
