# 08 · Compute and Containers

Everything in the original docs about container fundamentals still applies: images and
layers, PID 1, foreground processes, the entrypoint pattern. What changes is **who
schedules the containers** and **where the images live**.

---

## Artifact Registry

**What it is.** Google's managed package registry (Docker images, plus language
packages). It replaces the deprecated Container Registry. Repositories are regional
and IAM-controlled.

**How this project will implement it**
- One Docker repository: `europe-west1-docker.pkg.dev/<project>/inception`.
- Images are tagged with the **git SHA** (and `latest` only for convenience) and
  **deployed by digest** (`…/wordpress@sha256:…`), so what runs is exactly what CI
  scanned.
- **Cleanup policies** keep the last N versions, which keeps storage costs flat.
- **Vulnerability scanning** (Artifact Analysis) is optional and paid. Trivy in CI is
  the free baseline.

**References**
- Artifact Registry overview: <https://cloud.google.com/artifact-registry/docs/overview>
- Cleanup policies: <https://cloud.google.com/artifact-registry/docs/repositories/cleanup-policy>
- Artifact Analysis scanning: <https://cloud.google.com/artifact-analysis/docs/container-scanning-overview>

---

## Cloud Run (Phase 1, the main runtime)

**What it is.** A managed platform that runs containers on request. It scales from
zero to N instances, you pay for usage, and there are no servers to patch. A
**service** has immutable **revisions**. Traffic can be split between revisions,
which makes rollback a single command.

**The container contract (what my images must do)**
- Listen on `$PORT` (8080 by default) on the **ingress container**.
- Be stateless: the local file system is in-memory and lost when the instance stops.
- Start quickly and handle `SIGTERM` (the PID 1 lessons from the original project
  apply directly).
- Log to stdout/stderr. Cloud Logging collects it automatically.

### Sidecars: keeping "one process per container"

Cloud Run supports **multiple containers per instance**. Exactly one is the ingress
container, the others are sidecars. They share `localhost` and can share in-memory
volumes. That lets the original NGINX → PHP-FPM split survive unchanged:

```
Cloud Run instance
├── nginx      (ingress, :8080)  ── fastcgi_pass 127.0.0.1:9000
└── wordpress  (sidecar, php-fpm :9000)
     container dependency: nginx starts after wordpress is ready (startup probe)
```

### Handling WordPress state

| What | Where it lives | Why |
|---|---|---|
| WordPress core, themes, plugins | **Baked into the image** | Immutable. Updates go through CI, not the admin panel (`DISALLOW_FILE_MODS`) |
| `wp-content/uploads` | Cloud Storage, through a Cloud Run **Cloud Storage volume mount** (FUSE) | Shared between instances, durable |
| Database | Cloud SQL | Managed |
| Secrets | Secret Manager volume mounts | Files, as in the original project |

The FUSE mount is not a POSIX disk (no file locking, higher latency). That is
acceptable for media uploads and is the reason code doesn't live there. If it
causes problems, the fallback is an offload plugin that writes to Cloud Storage
through the API.

**Planned settings:** `min-instances=0` (dev, cost) / `1` (demo, no cold start),
`max-instances=3` (cost ceiling), CPU allocated only during requests, startup CPU
boost on, ingress `internal-and-cloud-load-balancing`.

**References**
- Cloud Run overview: <https://cloud.google.com/run/docs/overview/what-is-cloud-run>
- Container runtime contract: <https://cloud.google.com/run/docs/container-contract>
- Multi-container (sidecars): <https://cloud.google.com/run/docs/deploying#sidecars>
- Cloud Storage volume mounts: <https://cloud.google.com/run/docs/configuring/services/cloud-storage-volume-mounts>
- Ingress settings: <https://cloud.google.com/run/docs/securing/ingress>
- Rollbacks and traffic migration: <https://cloud.google.com/run/docs/rollouts-rollbacks-traffic-migration>
- Connect to Cloud SQL from Cloud Run: <https://cloud.google.com/sql/docs/mysql/connect-run>

---

## GKE Autopilot (Phase 3, the second runtime)

**What it is.** Managed Kubernetes where Google also manages the nodes. You deploy Pods
and pay for the CPU and memory they request.

**Why here.** Kubernetes is the container skill that carries over to other clouds and
on-premises. Running the **same images** on both platforms also gives an honest
comparison. Cloud Run stays the main runtime, because one small site doesn't need a
cluster ([ADR 0011](adr/0011-gke-autopilot-as-second-runtime.md)).

**From Compose to Kubernetes.** Most of what Inception taught has a direct equivalent:

| Docker Compose (original) | Cloud Run | GKE |
|---|---|---|
| Service | Service + revision | Deployment + Service |
| NGINX and PHP-FPM containers | Ingress container + sidecar | Two containers in one Pod, talking over `localhost` |
| `healthcheck` | Startup and liveness probes | Startup, readiness and liveness probes |
| `depends_on: service_healthy` | Container dependency | Readiness probe: no traffic until ready |
| `restart: unless-stopped` | Automatic | Deployment controller |
| `secrets:` → `/run/secrets` | Secret volume mount | Secret Manager add-on (`SecretProviderClass`), also files |
| Named volume for uploads | Cloud Storage volume mount | Cloud Storage FUSE CSI driver |
| Bridge network | Nothing exposed but the ingress container | NetworkPolicy |
| `ports: 443` on NGINX | Load balancer | Gateway API (creates a load balancer) |

**How this project will implement it**

| Concern | Decision |
|---|---|
| Cluster | One Autopilot cluster in `infra/envs/gke`, with its own Terraform state. Private nodes, and Cloud NAT for outbound traffic |
| Manifests | Kustomize: `k8s/base` plus `overlays/dev` and `overlays/prod` |
| Identity | Workload Identity Federation for GKE: the Kubernetes service account gets IAM roles directly, with no keys |
| Scaling | HPA on CPU, 2 to 4 replicas, and a PodDisruptionBudget of at least 1 available |
| Entry point | Gateway on `gke.${DOMAIN}` with the same certificate, SSL policy and Cloud Armor rules |
| Data | Same Cloud SQL instance, separate `wordpress_gke` database and uploads bucket. `WP_HOME` and `WP_SITEURL` come from the environment |
| Delivery | Cloud Deploy ([10](10-ci-cd.md)) |
| Lifetime | `make gke-up` before a session, `make gke-down` after it ([13](13-cost-management.md)) |

**References**
- Autopilot overview: <https://cloud.google.com/kubernetes-engine/docs/concepts/autopilot-overview>
- Gateway API on GKE: <https://cloud.google.com/kubernetes-engine/docs/concepts/gateway-api>
- Workload Identity Federation for GKE: <https://cloud.google.com/kubernetes-engine/docs/concepts/workload-identity>
- Secret Manager add-on: <https://docs.cloud.google.com/secret-manager/docs/secret-manager-managed-csi-component>
- Cloud Storage FUSE CSI driver: <https://cloud.google.com/kubernetes-engine/docs/how-to/persistent-volumes/cloud-storage-fuse-csi-driver>
- Kubernetes documentation: <https://kubernetes.io/docs/home/>
- Kustomize: <https://kubectl.docs.kubernetes.io/references/kustomize/>

---

## Comparison to fill in after Phases 1 and 3

This table is one of the project's deliverables. It is filled in with measured
numbers, not guesses:

| Metric | Original (local VM) | Cloud Run | GKE Autopilot |
|---|---|---|---|
| Monthly cost, idle | €0 (my laptop) | | |
| Monthly cost, light traffic | €0 (my laptop) | | |
| Time from clone to working site | | | |
| Time to deploy a code change | | | |
| Time to roll back | | | |
| p95 latency under the same load test | | | |
| Cold-start latency | — | | — (replicas always running) |
| Things I have to patch | Host OS, all images | Images only | Images, plus cluster upgrade windows |
| Lines of deployment config | | | |
| What happens when an instance dies | Service is down until restarted | Replaced automatically | Replaced automatically, other replicas serve |
