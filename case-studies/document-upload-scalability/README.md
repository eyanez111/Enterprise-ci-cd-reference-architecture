# Kubernetes Scalability Case Study — Document Upload Platform

> Interview exercise and future hands-on lab. The application, incident and metrics are fictional; they are not measurements from a deployed system. The exercise is intentionally problem-first, with no prescribed solution.

## 1. Business context

A SaaS application allows customers to upload PDF, Word and image documents, view upload status, and retrieve their files. Documents are validated, scanned for malware, and processed to extract metadata. No AI model is required.

The platform must support multiple tenants, protect customer documents and scale during bursts without depending on a particular cloud provider or commercial observability product.

## 2. Current architecture

```mermaid
flowchart LR
    U[Web clients] --> T[Traefik ingress]
    T --> S[Kubernetes Service]
    S --> A[Upload API pods]
    A --> P[(PostgreSQL)]
    A --> O[(S3-compatible object storage)]
    A --> D[Validation, scanning and metadata extraction]
    D --> O
    A -. metrics .-> M[Prometheus]
    T -. metrics .-> M
    M --> G[Grafana]
```

- React frontend and Node.js/TypeScript API.
- Upload requests stream through Traefik to the API, which stages documents in temporary pod storage before writing to S3-compatible object storage.
- Validation, malware scanning and metadata extraction run in the API process before the request completes.
- PostgreSQL stores tenant, document and status metadata; each API replica maintains its own connection pool.
- The API runs on Kubernetes using the reusable Application Helm chart and is managed by Argo CD. Production traffic can be progressively shifted through Traefik with Argo Rollouts.
- Prometheus and Grafana are available; some application and infrastructure metrics are not yet instrumented.

## 3. The incident

A new customer launches a bulk upload campaign. Traffic increases rapidly from 10 to 100 attempted uploads per second. Documents are typically 5 MiB, with some as large as 50 MiB.

Users report stalled uploads, gateway timeouts, duplicate submissions and inconsistent processing status. Kubernetes adds pods, but successful throughput plateaus. Some new pods remain Pending; others restart. The database also becomes slow.

No release or configuration change coincides with the onset. The load generator keeps sending new requests at the target rate, and client retries add further pressure. Operators are asked to restore service without losing customer documents or creating duplicate records.

## 4. Evidence supplied to the candidate

Illustrative snapshots, not real benchmark results. Baseline and incident measurements represent separate five-minute windows after the system has stabilized at each offered load. Latency is measured for successful requests only; HTTP failure rate includes timed-out requests observed by the client. Some uploads remain in flight at the end of each window.

| Signal | Baseline | Incident |
|---|---:|---:|
| Offered upload requests/s (new attempts, excluding retries) | 10 | 100 |
| Successful responses/s | 9.9 | 30 |
| Upload response p95 | 1.2 s | 24 s |
| HTTP failure rate (all completed attempts) | 0.5% | 55% |
| Ready API replicas | 3 | 8 |
| HPA desired replicas | 3 | 12 |
| Pending API replicas | 0 | 4 |
| Average CPU / requested CPU | 45% | 90% |
| Peak pod memory / memory limit | 45% | 99% |
| PostgreSQL open connections | 35 / 150 | 148 / 150 |
| PostgreSQL query p95 | 25 ms | 1.4 s |
| Traefik upstream timeouts/min | 0 | 900 |

Additional observations:

- API pods request 500m CPU and 512 MiB memory; limits are 2 CPU and 1 GiB memory.
- The HPA targets 70% CPU utilization, with a minimum of 3 and maximum of 12 replicas.
- Each API pod can open up to 20 PostgreSQL connections. PostgreSQL is configured for 150 total connections, including other clients and reserved capacity.
- Several containers report OOMKilled; some scheduling events report insufficient CPU or memory.
- Traefik returns 502/504 responses during the incident.
- Storage write latency, network throughput, per-stage processing latency, event-loop delay and temporary disk usage are not yet measured.
- No idempotency key is enforced; clients retry failed uploads.
- The system has no durable processing queue.

These observations are clues, not proof of a single root cause. The candidate must distinguish upstream symptoms, resource exhaustion and downstream bottlenecks.

## 5. Interview assignment

You are the Platform Engineering lead. Explain how you would:

1. Stabilize production during the incident and decide when to limit or reject traffic.
2. Establish a timeline, identify bottlenecks and validate hypotheses using Kubernetes events, pod logs, Traefik metrics, Prometheus, Grafana and PostgreSQL statistics.
3. Explain why adding replicas alone is not restoring throughput.
4. Redesign the upload and document-processing path to support spikes, protect shared dependencies and prevent duplicate processing.
5. Choose appropriate scaling signals, resource requests and limits, scheduling capacity and backpressure mechanisms.
6. Protect document confidentiality, enforce tenant isolation, validate file size and content, and manage incomplete uploads safely.
7. Define SLOs, alerting, load tests and a rollback strategy for the proposed changes.
8. Explain operational complexity, cost, trade-offs and the order in which you would deliver improvements.

## 6. Target outcomes

These are proposed lab acceptance criteria, not existing production commitments:

- Sustain 100 new upload attempts/s for 15 minutes using a defined file-size distribution (95% 5 MiB, 5% 50 MiB), then return to baseline without an unrecovered backlog. A full-scale target requires adequate network, storage and compute capacity.
- Accept at least 99% of valid uploads at target load; measure successful durable acceptance separately from processing completion.
- For 5 MiB files over a controlled test network, target p95 durable upload acceptance below 5 seconds; define a separate size-aware target for 50 MiB files.
- Target p95 processing completion below 60 seconds after durable acceptance for the standard 5 MiB test workload.
- No acknowledged document loss, unauthorized cross-tenant access or duplicate logical document records during controlled retry and failure tests.
- Demonstrate a deliberate overload scenario, an observable recovery, and a controlled application rollout/rollback.
- Use a smaller configurable workload for a low-cost local cluster and report the actual capacity reached rather than claiming the full-scale target was achieved.

## 7. Lab boundaries

- Cloud-agnostic Kubernetes: local kind/k3s or any compatible hosted or self-managed cluster.
- Traefik, Prometheus, Grafana, PostgreSQL and an S3-compatible object storage endpoint; no required AWS service or Datadog subscription.
- Reuse the repository's [Application Helm chart](../../helm-charts/application/), [GitOps Bootstrap chart](../../helm-charts/gitops-bootstrap/), [environment values](../../gitops/environments/) and [observability guide](../../helm-charts/observability/).
- Use k6 or an equivalent load generator and synthetic documents only; size the test to available resources.
- Keep the existing [CI/CD reference architecture](../../README.md) intact.

## 8. Expected candidate deliverables

A current-state diagnosis, an improved architecture diagram, a prioritized incident response and remediation plan, a scaling and capacity model, proposed Helm/GitOps changes, and a reproducible validation plan with measurable results.

**Status:** scenario definition only. Application code, deployment changes, load scripts, dashboards and a reference solution are intentionally deferred until the hands-on lab phase.
