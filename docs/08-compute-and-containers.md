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

## From Compose to Cloud Run

Most of what Inception taught has a direct equivalent:

| Docker Compose (original) | Cloud Run |
|---|---|
| Service | Service + revision (an immutable snapshot of the configuration) |
| NGINX and PHP-FPM containers | Ingress container + sidecar, talking over `localhost` |
| `healthcheck` | Startup and liveness probes |
| `depends_on: service_healthy` | Container dependency + startup probe |
| `restart: unless-stopped` | Automatic: a failed instance is replaced |
| `secrets:` → `/run/secrets` | Secret volume mount, also files |
| Named volume for uploads | Cloud Storage volume mount |
| Bridge network | Nothing exposed but the ingress container |
| `ports: 443` on NGINX | Load balancer + serverless NEG |

**Why not Kubernetes.** One small site, a few requests per minute, and one developer:
Cloud Run runs it with no cluster to size, upgrade or pay for while idle. Kubernetes is a
deliberate non-goal of this project ([ADR 0013](adr/0013-cloud-run-only.md)).

---

## Comparison to fill in after Phase 1

This table is one of the project's deliverables. It is filled in with measured
numbers, not guesses:

| Metric | Original (local VM) | Cloud Run |
|---|---|---|
| Monthly cost, idle | €0 (my laptop) | |
| Monthly cost, light traffic | €0 (my laptop) | |
| Time from clone to working site | | |
| Time to deploy a code change | | |
| Time to roll back | | |
| p95 latency under the same load test | | |
| Cold-start latency | — | |
| Things I have to patch | Host OS, all images | Images only |
| Lines of deployment config | | |
| What happens when an instance dies | Service is down until restarted | Replaced automatically |
