# Analysis of Reviewer Feedback

*Date: 2026-12-01 · Status: **decided on 2026-12-02 and applied to `PLAN.md` and `docs/`**.*

**My decisions** (section 5):

1. Drop Phase 1 (Compute Engine): **yes**, without the optional IaaS lab.
   [ADR 0009](docs/adr/0009-drop-the-rehost-phase.md)
2. CI/CD: **hybrid**. [ADR 0010](docs/adr/0010-cloud-build-for-delivery.md)
3. GKE: **add as a phase**. [ADR 0011](docs/adr/0011-gke-autopilot-as-second-runtime.md).
   Reversed on 2026-12-09: this project is Cloud Run only. [ADR 0013](docs/adr/0013-cloud-run-only.md)
4. Grafana: **remove**, not kept as a stretch goal. [ADR 0012](docs/adr/0012-native-monitoring-dashboards.md)

One detail changed while applying them: Cloud Build private pools are **not** used,
because the free build minutes only cover the default pool. Database tasks run as Cloud
Run jobs instead. The rest of this report is kept as written on 2026-12-01.

---

A cloud engineer reviewed the plan and suggested two changes:

1. **Use Cloud Build instead of a Compute Engine instance to deploy the containers**,
   either serverless ("bare cloud") or, for a more professional container deployment, on
   a **GKE cluster**.
2. **Use Cloud Logging and Cloud Monitoring instead of Grafana.** Prefer cloud-native
   services over importing external tools.

This report analyses each one against the plan as it stands. It focuses on **pros and
cons**, then gives a recommendation and lists which documents would change.

---

## 1. Suggestion 1: Cloud Build, and GKE, instead of the Compute Engine phase

### 1.0 What the suggestion contains

**Cloud Build doesn't run containers. It builds them and deploys them somewhere
else.** Cloud Build is a managed CI/CD service: it runs build steps (docker build,
tests, `terraform`, `gcloud run deploy`, `kubectl apply`…) and stops when they finish.
The containers then run on a *runtime*: Cloud Run, GKE, or Compute Engine.

The suggestion therefore contains three separate decisions, analysed one by one:

| # | Decision | Current plan | Suggested |
|---|---|---|---|
| 1a | Do we still need the **Compute Engine "rehost" phase**? | Phase 1: original compose stack on a GCE VM | Skip the VM |
| 1b | Which **CI/CD engine** builds and deploys? | GitHub Actions + Workload Identity Federation | Cloud Build |
| 1c | Which **runtime** runs the containers? | Cloud Run (Phase 2), GKE as a Phase 4 stretch goal | Serverless, or GKE as the "professional" option |

---

### 1a. Drop the Compute Engine rehost phase (Phase 1)

| Pros | Cons |
|---|---|
| **Saves the most time.** It removes Packer, the VM module, the startup script and secret-to-tmpfs logic, disk snapshots, Let's Encrypt on the VM, and a whole migration step | Less practice with **IaaS fundamentals**: VMs, machine types, disks, snapshots, images, firewall rules, IAP SSH. These are a large part of the Associate Cloud Engineer exam |
| Phase 1 is "the same project on a rented VM". A reviewer or recruiter may see it as **not much of an improvement**, which is exactly what this feedback suggests | The **IaaS vs serverless comparison** (cost, deploy time, rollback time, patching effort) loses its middle column |
| A VM running Docker Compose is a pattern companies are **moving away from**, so time spent on it is less valuable | No live **fallback stack** during the data migration. Small risk: the original local stack can serve as the source and the fallback instead |
| Removes an always-on VM from the bill and from the patching list | |
| The portfolio's story becomes clearer: *from a hand-built VM straight to managed container platforms* | |

**Mitigation for the cons.** The IaaS knowledge can be kept without a full phase. A
short "IaaS lab" section in the docs (create a VM with Terraform, reach it over IAP,
snapshot a disk, then destroy it) covers the exam topics in an afternoon. The data
migration can go straight from the local Inception stack: `mariadb-dump` → Cloud
Storage → `gcloud sql import`.

**Verdict: accept.** Drop Phase 1 as a deployment phase. Keep a small optional IaaS lab.

---

### 1b. Cloud Build instead of GitHub Actions

| Pros | Cons |
|---|---|
| **GCP-native.** Runs inside the project with a service account, so there is no external identity to federate and nothing leaves Google Cloud | **Less portable skill.** GitHub Actions is used across all clouds and appears in more job postings in general |
| Shows up in GCP job descriptions and in Google's certifications (ACE, Professional Cloud DevOps Engineer) | Pull-request experience is weaker: Terraform-plan-as-a-PR-comment and rich status checks need extra work |
| **Private pools** can run builds inside the VPC, so a build step can reach private Cloud SQL (for example to run a schema migration or a restore test) | Pipeline logic moves into `cloudbuild.yaml`, which has a smaller ecosystem than Actions' marketplace |
| Integrates directly with Artifact Registry, **Cloud Deploy**, and Binary Authorization. It can generate **SLSA build provenance** for images automatically | **The default service account is a trap.** For new projects, Cloud Build now defaults to the *Compute Engine default service account* (which has broad `Editor` rights). A dedicated user-specified service account must be configured, and Google calls that the most secure option |
| Free allowance: **2,500 build-minutes per month** (e2-standard-2, default pool), plenty for this project | The Workload Identity Federation work (ADR 0006), a strong security talking point, would no longer be needed for deployments |
| Triggers from GitHub through the Cloud Build GitHub App: the code stays on GitHub | |

**A hybrid keeps most of the pros of both:**

```
GitHub (code, pull requests)
  ├── GitHub Actions: lint only, no cloud credentials
  │     shellcheck · hadolint · terraform fmt/validate · tflint · trivy config · gitleaks
  └── Cloud Build trigger (GitHub App connection)
        PR:   docker build → trivy image → terraform plan → report status to GitHub
        main: build → push to Artifact Registry (with provenance) → terraform apply
              → deploy by digest (Cloud Run / Cloud Deploy → GKE) → smoke test → promote
```

Everything that touches GCP runs in Cloud Build, under a dedicated service account. The
GitHub side holds no credentials at all, which is a stronger security story than WIF.
WIF can still be mentioned in the docs as the alternative for teams that deploy from
GitHub Actions.

**Verdict: accept, as the hybrid above.** ADR 0006 would be superseded by a new ADR:
"Cloud Build as the deployment engine".

---

### 1c. Runtime: Cloud Run vs GKE (Autopilot)

The reviewer named GKE as the "more professional" option. Both are legitimate, and
they show different skills:

| | **Cloud Run** (current Phase 2) | **GKE Autopilot** |
|---|---|---|
| What you learn | Serverless containers, revisions, traffic splitting, sidecars, scale to zero | **Kubernetes**: Deployments, Services, Ingress/Gateway API, ConfigMaps/Secrets, HPA, probes, namespaces, NetworkPolicies, Helm or Kustomize, Workload Identity Federation for GKE |
| Job-market weight | Valued in GCP shops | **The most requested container skill in the industry**, and it carries over to EKS, AKS and on-premises |
| Cost at portfolio traffic | Close to zero when idle (scale to zero) | The cluster fee ($0.10/h) is covered by the GKE free-tier credit ($74.40/month, **one** Autopilot or zonal cluster per billing account). **Pods are billed for their requested CPU/memory while they run**, and there is no automatic scale to zero |
| Operational surface | Very small | Larger: release channels, upgrades, node or pod resource classes, RBAC |
| WordPress state | Cloud Storage volume mount | Cloud Storage FUSE CSI driver (same idea), or a PersistentVolume (a ReadWriteOnce disk limits you to one replica) |
| NGINX + PHP-FPM | Sidecars (ADR 0004) | Two containers in one Pod. This is the **native Kubernetes pattern**, so ADR 0004 becomes even more natural |
| Fit for one small WordPress site | Right-sized | Over-sized in production terms. In a portfolio, the point is to show you can run it |
| Deployment | `gcloud run deploy` / Cloud Build | Cloud Build → **Cloud Deploy** → GKE (Skaffold), with promotion and approvals between environments |

**Pros of moving to GKE**
- Kubernetes on a CV opens many more job postings than Cloud Run alone.
- Pods, probes, Secrets and volumes map almost one-to-one onto what Inception already
  taught with Compose (services, health checks, secrets, volumes). The story continues
  naturally: *Compose → Kubernetes*.
- Cloud Deploy and multi-environment promotion become realistic to show.

**Cons of moving to GKE**
- Ongoing cost while the cluster runs, unlike Cloud Run. It has to be strictly
  time-boxed (create, demo, destroy).
- More to learn before anything works, which increases the risk of an unfinished project.
- For an interviewer, *"I used Kubernetes for a single WordPress"* needs a good
  explanation. *"I deployed the same images to Cloud Run and to GKE and compared them"*
  is a strong one.

**Verdict: do both, in order.** Keep **Cloud Run as the main runtime** (Phase 2, cheap,
already designed). **Promote GKE Autopilot from a stretch goal to a full phase**, with
the same images, deployed by Cloud Build + Cloud Deploy. It is created for
demos and destroyed afterwards. The project then shows serverless *and* Kubernetes, and
the measured comparison moves from "VM vs Cloud Run" to "Cloud Run vs GKE", which is
more relevant.

---

## 2. Suggestion 2: Cloud Logging + Cloud Monitoring instead of Grafana

### 2.0 What it changes

The plan **already** uses Cloud Logging and Cloud Monitoring for everything except
*viewing*: logs, metrics, uptime checks (which replaced Blackbox), alert policies and
SLOs all live there today. Grafana was added (ADR 0008) as the dashboard layer only.
So this suggestion removes **one component**, the Grafana Cloud Run service, and
replaces it with **Cloud Monitoring dashboards** and the native console tools.

### 2.1 Pros and cons

| Pros | Cons |
|---|---|
| **Nothing to build, patch, scan or deploy.** One image, one service, one service account and one IAP backend fewer | **Less portable skill.** Grafana is used everywhere (any cloud, on-premises, Kubernetes), while Cloud Monitoring dashboards only exist on GCP |
| **Removes the riskiest open question** in the observability design: Grafana trusting the IAP JWT header as its login (marked "to validate" in ADR 0008) | Native dashboards are **less flexible** (fewer panel types, weaker cross-source templating) |
| **Dashboards as code are kept.** Cloud Monitoring dashboards are JSON and can be managed with Terraform (`google_monitoring_dashboard`), so the "dashboards live in git" principle survives | Some vendor lock-in for the observability layer |
| **Access control is plain IAM** (`monitoring.viewer`): no proxy, no second login system | It reverses a decision made only a week ago, which needs a short superseding ADR (that is normal ADR practice) |
| **Native integrations come free**: Log Analytics (SQL over logs), Error Reporting, Cloud Trace, the SLO and error-budget pages, uptime-check views, alert incidents linked to the dashboard | |
| **Consistent with the plan's own principle**: ADR 0007 already chose managed Cloud Monitoring over self-hosted Prometheus. Grafana was the one exception to that | |
| Matches what a GCP-focused team and the ACE exam expect a junior engineer to know first | |
| Slightly cheaper and simpler: no Cloud Run instance time, no Monitoring API reads from Grafana | |

### 2.2 What the observability layer would look like

```
Uptime checks (several regions) ──────┐
Cloud Run / Cloud SQL / LB metrics ───┼──► Cloud Monitoring ──► alert policies, SLOs ──► email
Logs (containers, LB, audit) ──► Cloud Logging ──► log-based metrics ──┘
                                     │
                                     └──► Log Analytics (SQL), Error Reporting

Dashboards: google_monitoring_dashboard (JSON in git, applied by Terraform)
  platform overview · Cloud Run · Cloud SQL · SLO / error budget · security (Armor, IAP) · cost proxy
```

The **planned dashboards stay the same**. Only the tool that renders them changes.

**Verdict: accept.** Supersede ADR 0008 with "Native Cloud Monitoring dashboards as
code". Keep *"Managed Service for Prometheus + Grafana"* as an optional stretch item, to
show multi-tool knowledge later, without making it a core dependency.

---

## 3. Summary

| Change | Recommendation | Main gain | Main loss | Effort to update docs |
|---|---|---|---|---|
| 1a. Drop the GCE rehost phase | **Accept** (keep a small optional IaaS lab) | Time, a clearer story | Some IaaS exam practice | Medium |
| 1b. Cloud Build as CI/CD | **Accept as a hybrid** (GitHub Actions lint-only, Cloud Build for everything touching GCP) | GCP-native, no credentials on GitHub, private pools, provenance | Some portability, PR UX | Medium |
| 1c. GKE | **Accept as an added phase**, with Cloud Run kept as the main runtime | Kubernetes on the CV, Cloud Run vs GKE comparison | Running cost while up, learning curve | Medium |
| 2. Native observability instead of Grafana | **Accept** | Less to run, no auth risk, native integrations, consistent principles | Grafana portability | Small |

The reviewer's direction is sound: **prefer managed and cloud-native services, and
show Kubernetes**. The two places where I suggest adjusting it rather than applying it
as-is:
- keep Cloud Run *and* add GKE, instead of replacing one with the other;
- keep GitHub Actions for credential-free linting next to Cloud Build.

### Resulting phase plan (if everything is accepted)

```
Phase 0  Foundations   project, budget, IAM, Terraform state, Artifact Registry,
                       Cloud Build GitHub connection + dedicated build service account
Phase 1  Cloud Run     Cloud SQL, LB + Cloud Armor, Secret Manager, Cloud Storage,
                       native monitoring (uptime checks, alerts, SLOs, dashboards as code)
                       data migrated straight from the local Inception stack
Phase 2  Delivery      Cloud Build pipeline (build → scan → provenance → deploy by digest
                       → smoke → promote/rollback), GitHub Actions lint, second environment
Phase 3  GKE Autopilot same images, Kubernetes manifests (Kustomize or Helm),
                       Cloud Deploy promotion, time-boxed, Cloud Run vs GKE comparison
Phase 4  Stretch       Binary Authorization, Managed Prometheus + Grafana, IaaS lab,
                       PSC for Cloud SQL, ACE certification
```

---

## 4. Documents affected if the changes are applied

| Document | Change |
|---|---|
| `README.md` | Mapping diagram (no GCE, Cloud Build, GKE, native monitoring) |
| `PLAN.md` | Phase restructure as above. Definitions of done updated |
| `docs/00-overview.md` | Phase list, skills table (Kubernetes, Cloud Build), principles table |
| `docs/01-architecture.md` | Remove the Phase 1 VM diagram and the Grafana route. Add a GKE variant. Layout: drop `packer/` and `modules/vm`, add `k8s/` (manifests) and `cloudbuild.yaml` |
| `docs/02-migration-strategy.md` | Rehost step removed, migration source = the local stack, mapping table |
| `docs/04-infrastructure-as-code.md` | Remove the Packer section (or move it to the IaaS lab) |
| `docs/05-identity-and-security.md` | Build SA instead of WIF as primary, `sa-grafana` removed, GKE Workload Identity |
| `docs/06-networking.md` | Phase 1 firewall rules removed. GKE (VPC-native cluster, Gateway) added |
| `docs/07-edge-load-balancing-tls.md` | Remove the `/grafana/` backend. Add GKE Gateway/Ingress as the second backend option |
| `docs/08-compute-and-containers.md` | GCE section → optional IaaS lab. GKE section expanded. Comparison table becomes Cloud Run vs GKE |
| `docs/10-ci-cd.md` | Rewritten around Cloud Build (+ Cloud Deploy), with GitHub Actions lint-only |
| `docs/11-observability.md` | Grafana section → native dashboards as code, Log Analytics, Error Reporting |
| `docs/12-operations-runbook.md` | Remove the VM and Grafana commands. Add `kubectl` / Cloud Deploy commands |
| `docs/13-cost-management.md` | Remove VM and Grafana rows. Add GKE (cluster fee credit, pod requests) and Cloud Build rows |
| `docs/14-best-practices-and-roadmap.md` | Trade-offs, certification map, CV blurb |
| `docs/adr/` | New ADRs: drop the rehost phase (supersedes 0002), Cloud Build (supersedes 0006), GKE as an added runtime, native dashboards (supersedes 0008). Old ADRs are marked *Superseded*, not deleted |
| `docs/sources.md` | Add Cloud Build, Cloud Deploy, GKE and dashboard sources. Remove the Packer and Grafana sources |

## 5. Decisions needed from me

1. Drop Phase 1 (GCE)? **Yes / No / Yes with an IaaS lab** (recommended)
2. CI/CD: **Cloud Build only / hybrid** (recommended) **/ keep GitHub Actions + WIF**
3. GKE: **replace Cloud Run / add as a phase** (recommended) **/ keep as stretch**
4. Grafana: **remove** (recommended) **/ keep / move to stretch**

---

## Sources

- Cloud Build overview: <https://cloud.google.com/build/docs/overview>
- Cloud Build pricing (2,500 free build-minutes per month): <https://cloud.google.com/build/pricing>
- Cloud Build default service account change: <https://docs.cloud.google.com/build/docs/cloud-build-service-account-updates>
- Cloud Build with a user-specified service account: <https://docs.cloud.google.com/build/docs/securing-builds/configure-user-specified-service-accounts>
- Connect Cloud Build to GitHub: <https://cloud.google.com/build/docs/automating-builds/github/connect-repo-github>
- Cloud Build private pools: <https://cloud.google.com/build/docs/private-pools/private-pools-overview>
- Cloud Build build provenance: <https://cloud.google.com/build/docs/securing-builds/generate-validate-build-provenance>
- Cloud Deploy overview: <https://cloud.google.com/deploy/docs/overview>
- GKE pricing and free tier: <https://cloud.google.com/kubernetes-engine/pricing>
- GKE Autopilot overview: <https://cloud.google.com/kubernetes-engine/docs/concepts/autopilot-overview>
- Cloud Storage FUSE CSI driver for GKE: <https://cloud.google.com/kubernetes-engine/docs/how-to/persistent-volumes/cloud-storage-fuse-csi-driver>
- Workload Identity Federation for GKE: <https://cloud.google.com/kubernetes-engine/docs/concepts/workload-identity>
- Cloud Monitoring dashboards: <https://cloud.google.com/monitoring/dashboards>
- Terraform `google_monitoring_dashboard`: <https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/monitoring_dashboard>
- Log Analytics: <https://cloud.google.com/logging/docs/log-analytics>
- Error Reporting: <https://cloud.google.com/error-reporting/docs>
- Associate Cloud Engineer: <https://cloud.google.com/learn/certification/cloud-engineer>
