# 0013 · Cloud Run only: no Kubernetes in this project

**Status:** Accepted (2026-12-09). Supersedes [0011](0011-gke-autopilot-as-second-runtime.md).

## Context
[ADR 0011](0011-gke-autopilot-as-second-runtime.md) added GKE Autopilot as a second
runtime, running the same WordPress images as Cloud Run. Looking at the plan again, the
GKE phase was there to show Kubernetes, not because the application needs it. One
WordPress site with little traffic is a natural fit for Cloud Run: it scales to zero and
has no cluster to size, upgrade or pay for while idle.

The goal of this project is also to **learn the cloud basics properly**: projects, IAM,
VPC networking, managed databases, load balancing, Terraform, delivery, monitoring and
cost. A Kubernetes phase would double the number of deployment definitions and take time
away from those basics.

## Decision
Cloud Run is the only runtime. The GKE phase is removed, along with Kustomize, Cloud
Deploy, Workload Identity Federation for GKE, the GKE subnet and Cloud NAT, the `gke`
hostname, `make gke-up` / `make gke-down`, and the GKE cost lines. The phases become:
0 Foundations, 1 Cloud Run platform, 2 Delivery, 3 Stretch goals.

## Alternatives considered
- **Keep GKE as Phase 3 (ADR 0011).** Shows Kubernetes, but for an application that
  doesn't need it, and at the cost of a cluster billed during every session.
- **Keep GKE as a stretch goal.** It would most likely never be built, and it keeps
  Kubernetes material in documents about a serverless platform.

## Consequences
- The project is smaller and every part of it is justified by the application.
- Each phase has time for study: concepts first, then the implementation.
- The measured comparison in [08](../08-compute-and-containers.md) is between the
  original VM and Cloud Run (it was Cloud Run vs GKE in [0009](0009-drop-the-rehost-phase.md)).
- The Managed Service for Prometheus item mentioned in
  [0007](0007-cloud-monitoring-over-self-hosted-prometheus.md) is dropped: it only made
  sense with a cluster.
- GKE is not practised here. The Associate Cloud Engineer exam covers it, so it needs
  separate study ([14](../14-best-practices-and-roadmap.md)).
