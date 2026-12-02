# 02 · Migration Strategy

## The vocabulary: the "Rs" of migration

Cloud migrations are usually described with a small set of strategies (Google's
migration guides and AWS's "7 Rs" use nearly the same list):

| Strategy | Meaning | Effort | Benefit |
|---|---|---|---|
| **Rehost** ("lift and shift") | Move the workload as it is onto cloud VMs | Low | Fast. You learn the cloud basics without changing the application |
| **Replatform** ("lift and optimize") | Swap pieces for managed services, keep the application | Medium | Less operational work: patching, backups and scaling are handled for you |
| **Refactor** ("re-architect") | Change the application to be cloud-native | High | Best scalability and cost, but it is a rewrite |
| **Retire** | Remove what isn't needed any more | — | Less to run and secure |
| **Retain** | Keep it where it is | — | — |

**This project replatforms**, plus a few targeted **retire** decisions. It doesn't
refactor WordPress itself: the application is the constant, and the infrastructure is
what changes. That is the realistic scenario for a junior cloud engineer, who usually
migrates applications they didn't write.

**Why there is no rehost step.** An earlier version of this plan first moved the Compose
stack to a Compute Engine VM. The application already runs in containers, so it can go
straight to a container platform, and a rented VM running Compose would add little to
the original project ([ADR 0009](adr/0009-drop-the-rehost-phase.md)).

The migration happens once, to Cloud Run. GKE comes later as a **second runtime for the
same images**, not as another migration ([ADR 0011](adr/0011-gke-autopilot-as-second-runtime.md)).

## Component mapping

| Original component | On Google Cloud | Decision |
|---|---|---|
| Packer + preseed, Vagrant + VirtualBox | Not needed: there are no VMs. Terraform creates everything | [ADR 0001](adr/0001-terraform-for-iac.md), [ADR 0009](adr/0009-drop-the-rehost-phase.md) |
| Docker Compose | Cloud Run service with sidecars. Kubernetes manifests on GKE in Phase 3 | [ADR 0011](adr/0011-gke-autopilot-as-second-runtime.md) |
| NGINX (TLS + routing) | Load balancer (TLS, routing) + NGINX container (FastCGI) | [ADR 0004](adr/0004-nginx-as-cloud-run-sidecar.md) |
| Private two-tier CA | Google-managed certificate | A public site needs publicly trusted certificates |
| WordPress + PHP-FPM | Immutable image, uploads on Cloud Storage | Container file systems are ephemeral |
| MariaDB | Cloud SQL for MySQL | [ADR 0003](adr/0003-cloud-sql-mysql.md) |
| Redis | Memorystore, optional | Cost-gated. WordPress works without it |
| Docker secrets (`secrets/*.txt`) | Secret Manager, mounted as files | The file-based contract is kept |
| vsftpd | Retired | [ADR 0005](adr/0005-retire-ftp.md) |
| Adminer | Retired in favour of Cloud SQL Studio (optionally Adminer behind IAP) | An admin UI must never be public |
| Static site (darkhttpd) | Backend bucket + Cloud CDN | No compute is needed for static files |
| Prometheus + Blackbox | Cloud Monitoring uptime checks, alerts, SLOs and dashboards | [ADR 0007](adr/0007-cloud-monitoring-over-self-hosted-prometheus.md), [ADR 0012](adr/0012-native-monitoring-dashboards.md) |
| `make` | `make` + Cloud Build + Cloud Deploy | [ADR 0010](adr/0010-cloud-build-for-delivery.md) |

## Risks and how the plan handles them

| Risk | Mitigation |
|---|---|
| Unexpected bill | A budget is set before anything else. Expensive resources are toggles. `make destroy` exists from day one. See [13](13-cost-management.md) |
| Data loss during the MariaDB → Cloud SQL move | Dump and restore with checksum verification, while the local Inception stack is kept until the new platform is verified (see [09](09-data-tier.md)) |
| WordPress writes to its own disk (plugins, uploads) | Immutable image for code. Only `uploads/` is writable, and it goes to Cloud Storage |
| GKE cluster left running after a session | Separate Terraform state and `make gke-down`, checked against the billing report |
| Cold starts on Cloud Run | `min-instances=0` in dev, documented trade-off. Startup CPU boost |
| Locking myself out (IAM mistakes) | Bootstrap keeps my user as project Owner. Deployer permissions are added only through Terraform |
| Secrets leaking into Terraform state | Terraform creates the *secret containers* only. Values are added out-of-band (see [05](05-identity-and-security.md)) |

## Migration steps for the data (local stack → Google Cloud)

```
1. Freeze writes    WordPress maintenance mode on the local stack
2. Export           mariadb-dump --single-transaction --routines --triggers wordpress
3. Upload           gcloud storage cp dump.sql.gz gs://<project>-migration/
4. Import           gcloud sql import sql <instance> gs://…/dump.sql.gz --database=wordpress
5. Media            gcloud storage rsync -r wp-content/uploads gs://<project>-uploads/
6. Verify           row counts per table + a checksum of the uploads, compared on both sides
7. Rewrite URLs     wp search-replace from the old domain to the new one (Cloud Run job)
8. Go live          make smoke, then publish the DNS record
9. Keep the source  the local stack and the dump stay until a backup restore has been tested
```

## References

- Migrate to Google Cloud, getting started: <https://cloud.google.com/architecture/migration-to-gcp-getting-started>
- Cloud Architecture Center: <https://cloud.google.com/architecture>
- Google Cloud Well-Architected Framework: <https://cloud.google.com/architecture/framework>
