# 14 · Best Practices, Trade-offs and Roadmap

## Mapping to the Google Cloud Well-Architected Framework

Google's Well-Architected Framework groups best practices into pillars. Each one
maps to concrete decisions in this project. This table is useful for a README, an
interview, or a design review:

| Pillar | What this project does |
|---|---|
| **Operational excellence** | Everything in Terraform, one Makefile interface, CI/CD with plan-on-PR, a runbook with tested procedures, structured logs, dashboards versioned in git |
| **Security, privacy and compliance** | Least-privilege SA per workload, no SA keys, separate build identities for pull requests and `main`, no GCP access from GitHub, Secret Manager, private-IP-only database, no SSH hosts, Cloud Armor WAF, TLS 1.2+, audit logs |
| **Reliability** | Regional managed services, health-gated rollouts, revision-based rollback, PITR backups with restore tests, uptime checks and SLOs |
| **Cost optimization** | Budgets first, labels, scale-to-zero, cost-gated optional resources, GKE only during sessions, measured cost comparison between Cloud Run and GKE |
| **Performance optimization** | CDN for static content, object cache as a measured experiment, right-sizing from metrics instead of guesses |

**References**
- Google Cloud Well-Architected Framework: <https://cloud.google.com/architecture/framework>

---

## Design trade-offs

| Decision | Alternative | Why this choice |
|---|---|---|
| Straight to Cloud Run | Rehost on a Compute Engine VM first | The application is already containerized. A VM running Compose adds little ([ADR 0009](adr/0009-drop-the-rehost-phase.md)) |
| Cloud Run as the main runtime, GKE as the second | Only one of them | Cloud Run fits one small site. GKE shows Kubernetes and gives a real comparison ([ADR 0011](adr/0011-gke-autopilot-as-second-runtime.md)) |
| Cloud SQL for MySQL | MariaDB on a VM | Managed backups, PITR, patching. MariaDB isn't offered ([ADR 0003](adr/0003-cloud-sql-mysql.md)) |
| NGINX sidecar | Apache-based PHP image | Keeps one process per container and reuses the original config ([ADR 0004](adr/0004-nginx-as-cloud-run-sidecar.md)) |
| Retire FTP | SFTP server on a VM | Cleartext credentials, an always-on host. Cloud Storage + IAM is safer ([ADR 0005](adr/0005-retire-ftp.md)) |
| Cloud Build for delivery, GitHub Actions for linting | GitHub Actions + WIF for everything | GitHub holds no GCP access, and builds run as dedicated service accounts ([ADR 0010](adr/0010-cloud-build-for-delivery.md)) |
| Cloud Monitoring | Self-hosted Prometheus | Nothing to run. Probes from outside the network ([ADR 0007](adr/0007-cloud-monitoring-over-self-hosted-prometheus.md)) |
| Native dashboards in Terraform | Grafana | Nothing to run or secure, still versioned in git ([ADR 0012](adr/0012-native-monitoring-dashboards.md)) |
| Private service access | Private Service Connect | Most common pattern first. PSC is on the roadmap |
| Memorystore off by default | Always on | It would dominate the bill. Its value is measured, not assumed |

---

## Roadmap after Phase 3 (Phase 4 and beyond)

- **Binary Authorization**: only images Cloud Build built can be deployed.
- **Managed Service for Prometheus** on GKE, with the original PromQL alert rules.
- **Private Service Connect** for Cloud SQL, removing VPC peering.
- **Organization policies** (no SA keys, no external IPs, allowed regions) if an
  organization is created (Cloud Identity Free).
- **Multi-region** design on paper: what would change for 99.9 %, and at what cost.
- **Terraform tests** (`terraform test`) for the modules.

---

## Certification map: Associate Cloud Engineer

The Associate Cloud Engineer certification is the usual entry-level target for this
kind of role. Its exam guide is organized in sections that this project covers in
practice. Check the current guide before studying, because it is revised periodically.

| Exam guide section | Where this project practices it |
|---|---|
| Setting up a cloud solution environment | Phase 0: projects, billing, budgets, APIs, gcloud, IAM basics ([03](03-gcp-foundations.md)) |
| Planning and implementing a cloud solution | Cloud Run, GKE, Cloud SQL, Cloud Storage, VPC, load balancing, Terraform ([04](04-infrastructure-as-code.md)–[09](09-data-tier.md)) |
| Ensuring successful operation of a cloud solution | Backups, Cloud Run revisions, GKE workloads, logging, monitoring, alerts ([11](11-observability.md), [12](12-operations-runbook.md)) |
| Configuring access and security | IAM roles, service accounts, impersonation, audit logs ([05](05-identity-and-security.md)) |

**Not covered by this project:** Compute Engine (machine types, disks, snapshots, images,
instance groups, SSH through IAP). The exam asks about it, so it needs separate study,
for example with the Skills Boost labs.

**References**
- Associate Cloud Engineer: <https://cloud.google.com/learn/certification/cloud-engineer>
- Google Cloud Skills Boost: <https://www.cloudskillsboost.google/>

---

## How to present this project

A short version for a CV or LinkedIn, to update with real numbers at the end:

> *Migrated a containerized WordPress platform from a local VM to Google Cloud (Cloud Run
> and Cloud SQL), then ran the same images on GKE Autopilot and measured the difference in
> cost, latency and operational effort. Everything is in Terraform and delivered with
> Cloud Build and Cloud Deploy, with no service account keys. Private-IP-only database,
> Secret Manager, global HTTPS load balancer with Cloud Armor, uptime checks, SLO
> burn-rate alerting and dashboards as code. Every decision is documented in ADRs.*

Interview stories this project should be able to tell, with evidence from the repo:
1. A security decision: why a pull request builds with a read-only identity.
2. A cost decision: the GKE cluster only exists during sessions, Memorystore is off, and the LB has a fixed cost.
3. A failure: a broken deploy, how the alert fired, how the rollback worked.
4. A migration: moving data from MariaDB to Cloud SQL, and how it was verified.
5. A comparison: the same images on Cloud Run and GKE, and when I would choose each.
6. A changed decision: what a reviewer suggested, what I accepted, and why (ADRs 0009 to 0012).

## Lessons learned

*To be written during implementation, as in the original project.*
