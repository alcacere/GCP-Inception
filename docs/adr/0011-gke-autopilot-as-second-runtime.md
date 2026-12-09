# 0011 · Add GKE Autopilot as a second runtime, next to Cloud Run

**Status:** Superseded by [0013](0013-cloud-run-only.md) on 2026-12-09 (accepted 2026-12-02)

## Context
GKE was a stretch goal. The reviewer described it as the more professional way to
deploy a containerized application, and Kubernetes is widely requested in job postings.
For one small WordPress site, though, Cloud Run is the better fit: it scales to zero and
has no cluster to operate.

## Decision
Cloud Run stays the main runtime. GKE Autopilot becomes Phase 3 and runs the **same
image digests**, described with Kustomize manifests and released with Cloud Deploy. It
has its own Terraform state, hostname (`gke.${DOMAIN}`), database and uploads bucket,
and exists only during work and demo sessions.

## Alternatives considered
- **Replace Cloud Run with GKE.** One platform to learn, but pods cost money around the
  clock and the serverless half of the story is lost.
- **Keep GKE as a stretch goal.** Cheaper, but likely never built.
- **GKE Standard.** More control over nodes, and more node management.
- **Helm instead of Kustomize.** Better for distributing charts to others. Plain
  manifests with overlays are easier to read and enough for one application.

## Consequences
- The project shows serverless and Kubernetes, with a measured comparison.
- The Gateway creates a second load balancer, billed while the cluster is up.
- Two sets of deployment definitions must be kept in step.
- The GKE free-tier credit covers the cluster fee of one cluster, not the pods, so `dev`
  and `prod` are namespaces in one cluster. A real company would usually separate them.
