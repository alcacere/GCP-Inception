# Project Plan

This plan moves Inception to GCP in phases. Each phase ends in a working, demonstrable,
**torn-down-able** system. A phase is done only when its *definition of done* is met
and the docs are updated.

The migration is a **replatform**: the application stays the same and goes straight
from the local VM to **Cloud Run**, Google Cloud's serverless container platform. The
reasoning is in [docs/02-migration-strategy.md](docs/02-migration-strategy.md).

This project is about **learning the cloud basics properly**: projects and billing, IAM,
VPC networking, managed databases, load balancing, infrastructure as code, delivery,
monitoring and cost. Kubernetes is out of scope ([ADR 0013](docs/adr/0013-cloud-run-only.md)).
Each phase starts with a short list of concepts to study before writing any code, and the
phase is not done until I can explain them without notes.

---

## Phase 0 · Foundations

**Goal:** a safe, cost-controlled GCP environment that Terraform and Cloud Build can work in.

**Study first:** the resource hierarchy (organization, folders, projects), billing accounts
and budgets, IAM (principals, roles, policies, service accounts), APIs and quotas,
Terraform state and providers.

- [ ] Create a GCP project (`inception-gcp-<suffix>`) and link billing
- [ ] **Budget with alerts** at 50 / 90 / 100 % *before anything else is deployed*
- [ ] Install and configure `gcloud`, Terraform (or OpenTofu), `tflint`
- [ ] `infra/bootstrap/`: enable APIs, create the Terraform state bucket (versioned,
      uniform bucket-level access, public access prevention)
- [ ] Artifact Registry Docker repository
- [ ] Cloud Build connection to the GitHub repository (Cloud Build GitHub App)
- [ ] Two dedicated build service accounts: `sa-build-plan` (read-only, pull requests)
      and `sa-build-deploy` (`main` only)
- [ ] GitHub Actions lint workflow with no cloud credentials
- [ ] Labels convention (`project=inception`, `env=dev`, `phase=N`)

**Definition of done**
- `make bootstrap` is idempotent: running it twice changes nothing
- A pull request triggers a Cloud Build `terraform plan` running as `sa-build-plan`
- No trigger uses a default service account, and no service account has a JSON key
- GitHub holds no GCP credential of any kind
- A test budget alert email has been received

Docs: [03](docs/03-gcp-foundations.md), [04](docs/04-infrastructure-as-code.md), [05](docs/05-identity-and-security.md), [13](docs/13-cost-management.md)

---

## Phase 1 · Cloud Run platform

**Goal:** the site running on managed services, keeping the Inception principles: one
process per container, a single TLS entry point, secrets as files, a private data tier.

**Study first:** VPCs, subnets and firewall rules, private services access, the Cloud Run
model (services, revisions, instances, concurrency, scale to zero), Cloud SQL, the parts of
an Application Load Balancer (forwarding rule, proxy, URL map, backend service, NEG),
TLS certificates and DNS, Cloud Logging and Cloud Monitoring.

- [ ] Terraform `network` module: custom VPC, subnet, private service access
- [ ] **Cloud SQL for MySQL** with private IP only, automated backups and PITR
- [ ] Data migrated **straight from the local Inception stack** (dump → Cloud Storage → import)
- [ ] **Cloud Run** `wordpress` service: NGINX ingress container + PHP-FPM sidecar,
      Direct VPC egress, secrets mounted as files from Secret Manager
- [ ] Immutable WordPress image (core + plugins baked in). Uploads go to Cloud Storage
- [ ] Static portfolio in a Cloud Storage **backend bucket** with Cloud CDN
- [ ] Cloud DNS zone and **global external Application Load Balancer**: serverless NEG +
      backend bucket, Google-managed certificate, SSL policy (`MODERN`, minimum TLS 1.2), no port 80
- [ ] **Cloud Armor** security policy (OWASP preconfigured rules, rate limiting on `/wp-login.php`)
- [ ] Cloud Run ingress = `internal-and-cloud-load-balancing` (the `*.run.app` URL is closed)
- [ ] Database admin: Cloud SQL Studio (IAM-gated). Adminer behind IAP is an optional exercise
- [ ] Memorystore as an **optional** Terraform toggle, off by default (see [13](docs/13-cost-management.md))
- [ ] Cloud Logging and Cloud Monitoring: uptime checks (HTTPS + certificate expiry), alert
      policies, an availability SLO with a burn-rate alert, and **dashboards as code** in Terraform

**Definition of done**
- `make apply && make deploy && make smoke` from a fresh clone gives a working HTTPS site
- No VM is involved in serving traffic
- Row counts and upload checksums match between the local stack and GCP
- Cloud SQL has no public IP, and no secret value appears in any `describe` output or Terraform state
- TLS 1.1 is refused and port 80 is closed
- The dashboards are recreated by `terraform apply` alone

Docs: [06](docs/06-networking.md), [07](docs/07-edge-load-balancing-tls.md), [08](docs/08-compute-and-containers.md), [09](docs/09-data-tier.md), [11](docs/11-observability.md)

---

## Phase 2 · Delivery

**Goal:** turn the deployment into a pipeline anyone could operate.

**Study first:** Cloud Build (triggers, steps, service accounts, approvals), Artifact
Registry and image digests, Cloud Run traffic splitting and revision tags, environments
from shared Terraform modules, backup and restore.

- [ ] **GitHub Actions** (lint only): ShellCheck, hadolint, `terraform fmt/validate`, tflint,
      Trivy config, gitleaks
- [ ] **Cloud Build** on pull requests: image build, Trivy image scan, `terraform plan`
- [ ] **Cloud Build** on `main`: build → scan → push with provenance → deploy by digest with
      no traffic → smoke test on the preview hostname → promote
- [ ] `terraform apply` in its own trigger, with Cloud Build **manual approval**
- [ ] A second environment (`prod`) from the same modules, with different variables
- [ ] Scheduled backup-restore test (restore the Cloud SQL backup to a scratch instance)

**Definition of done**
- A merge to `main` reaches production traffic with no manual `gcloud` command
- A deliberately broken image never receives traffic, and the failed build sends an alert
- Rolling back to the previous revision takes one command and is timed
- A restored backup passes the row-count check

Docs: [10](docs/10-ci-cd.md), [12](docs/12-operations-runbook.md)

---

## Phase 3 · Stretch goals (pick by interest)

- [ ] Binary Authorization (deploy only images that Cloud Build built)
- [ ] Cloud Run function as a budget kill switch (see [13](docs/13-cost-management.md))
- [ ] Adminer behind Identity-Aware Proxy
- [ ] Private Service Connect for Cloud SQL
- [ ] Organization policy constraints (requires an organization)
- [ ] Google Cloud Associate Cloud Engineer certification (see [14](docs/14-best-practices-and-roadmap.md))

---

## Open decisions

| # | Question | Default until decided |
|---|---|---|
| 1 | Domain name: buy a cheap domain, or use a subdomain I already own? | Needed from Phase 1 (the managed certificate needs one) |
| 2 | Region | `europe-west1` (lower-cost tier). `europe-southwest1` (Madrid) if latency matters more than cost |
| 3 | Terraform or OpenTofu | Terraform (most common in job postings). Code stays compatible with both |
| 4 | Keep Memorystore? | Off by default; turned on only for a demo |
| 5 | Free trial credits | Start Phase 1 inside the free trial window to absorb mistakes |

## Decided

| Date | Decision | Record |
|---|---|---|
| 2026-12-02 | No Compute Engine phase | [ADR 0009](docs/adr/0009-drop-the-rehost-phase.md) |
| 2026-12-02 | Cloud Build deploys, GitHub Actions only lints | [ADR 0010](docs/adr/0010-cloud-build-for-delivery.md) |
| 2026-12-02 | GKE Autopilot is a full phase next to Cloud Run (superseded) | [ADR 0011](docs/adr/0011-gke-autopilot-as-second-runtime.md) |
| 2026-12-02 | Native Cloud Monitoring dashboards, no Grafana | [ADR 0012](docs/adr/0012-native-monitoring-dashboards.md) |

| 2026-12-09 | Cloud Run only, no Kubernetes in this project | [ADR 0013](docs/adr/0013-cloud-run-only.md) |

The analysis behind the 2026-12-02 decisions is in [FEEDBACK-ANALYSIS.md](FEEDBACK-ANALYSIS.md).
