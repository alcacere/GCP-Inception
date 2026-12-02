# 05 · Identity and Security

In the original project, security came mostly from **what wasn't exposed**: one port,
a private network, secrets as files. On a public cloud the biggest attack surface is
**identity**: who (or what) is allowed to call which API. This page covers that layer.

---

## IAM: principals, roles, policies

**What it is.** An IAM **policy** binds **principals** (users, groups, service
accounts, federated identities) to **roles** (collections of permissions) on a
**resource** (organization, folder, project, or an individual resource such as one
secret or one bucket). Policies are inherited down the hierarchy.

| Role type | Example | Use |
|---|---|---|
| Basic | `roles/owner`, `roles/editor` | Too broad. Avoided except for my own bootstrap user |
| Predefined | `roles/run.invoker`, `roles/cloudsql.client` | The default choice |
| Custom | `projects/…/roles/inceptionDeployer` | Only if no predefined role is narrow enough |

**Rule used everywhere in this project:** grant the narrowest predefined role, on the
narrowest resource possible (a single secret, not the project).

**References**
- IAM overview: <https://cloud.google.com/iam/docs/overview>
- Roles reference: <https://cloud.google.com/iam/docs/understanding-roles>
- Use IAM securely: <https://cloud.google.com/iam/docs/using-iam-securely>

---

## Service accounts: one per workload

**What it is.** A service account is an identity for software. A workload *attached*
to a service account (a Cloud Run service, a build) gets short-lived tokens from the
metadata server automatically, so **no key file is needed**.

**How this project will implement it**

| Service account | Used by | Roles (scope) |
|---|---|---|
| `sa-wordpress` | Cloud Run `wordpress` | `cloudsql.client` (project), `secretmanager.secretAccessor` (on each of its secrets only), `storage.objectUser` (uploads bucket only), `logging.logWriter`, `monitoring.metricWriter` |
| GKE `wordpress` Pods (Phase 3) | Kubernetes service account, through Workload Identity Federation for GKE | `secretmanager.secretAccessor` (its secrets), `storage.objectUser` (its uploads bucket) |
| `sa-build-plan` | Cloud Build, pull requests | Read-only roles for `terraform plan`, read on the state bucket, `logging.logWriter`. **No access to secret values** |
| `sa-build-deploy` | Cloud Build, `main` only | Admin roles for the managed products, `artifactregistry.writer`, `iam.serviceAccountUser` on the workload SAs only. Never `owner` |
| `sa-clouddeploy` | Cloud Deploy (Phase 3) | `clouddeploy.jobRunner`, `container.developer` |

The Compute Engine default service account (which can hold `Editor`) is **never
used**. Each workload names its own service account explicitly.

**References**
- Service accounts overview: <https://cloud.google.com/iam/docs/service-account-overview>
- Best practices for service accounts: <https://cloud.google.com/iam/docs/best-practices-service-accounts>

---

## Build identities (keyless delivery)

**What it is.** Cloud Build runs inside the project as a service account, so it gets
short-lived tokens the same way Cloud Run does. No key exists, and GCP doesn't have to
trust an outside identity provider.

```
GitHub ──event──► Cloud Build GitHub App ──► trigger
                                              ├── pull request → sa-build-plan    (read-only)
                                              └── main         → sa-build-deploy  (can change things)
```

**The important part is which account a trigger uses.** In new projects, Cloud Build
falls back to the Compute Engine default service account. Every trigger here names its
own, and the pull-request account is read-only because a pull request can change the
build file it runs.

See [ADR 0010](adr/0010-cloud-build-for-delivery.md). The earlier design, GitHub Actions
with Workload Identity Federation, is in [ADR 0006](adr/0006-keyless-ci-with-wif.md).

**References**
- User-specified build service accounts: <https://docs.cloud.google.com/build/docs/securing-builds/configure-user-specified-service-accounts>
- Default build service account change: <https://docs.cloud.google.com/build/docs/cloud-build-service-account-updates>

---

## Workload Identity Federation for GKE (Phase 3)

**What it is.** Lets a **Kubernetes service account** be used directly in IAM policies,
so Pods call Google APIs without keys. It is always on in Autopilot clusters.

**How this project will implement it.** Each namespace has its own Kubernetes service
account with access to only its own secrets and uploads bucket.

**References**
- Workload Identity Federation for GKE: <https://cloud.google.com/kubernetes-engine/docs/concepts/workload-identity>

---

## Secret Manager

**What it is.** A managed store for small secrets. Each **secret** holds
**versions**. Access is controlled per secret with IAM and every access is recorded in
audit logs. Replication policy and optional customer-managed keys (CMEK) are set per
secret.

**Mapping from the original project**

| Original | GCP |
|---|---|
| `secrets/db_password.txt` generated by `generate-secrets.sh` | Secret `db-password`, version added once by `tools/seed-secrets.sh` |
| `secrets:` in compose → `/run/secrets/db_password` | Cloud Run **secret volume mount**, and the Secret Manager add-on on GKE: still a file at the same kind of path |
| Rotation = edit the file + restart | Add a new version → Cloud Run uses `latest` or a pinned version → new revision |

**Keeping secret values out of Terraform.** Terraform creates the secret *resource*
and its IAM bindings, but **not the version** (the value). Values are added by a
small script that generates them locally and pipes them straight to
`gcloud secrets versions add --data-file=-`, so they never touch disk or Terraform state.

Cloud SQL users are the one exception worth knowing about: the password must be set
on the instance too. The plan is to use **Cloud SQL IAM database authentication**
where the client supports it, and otherwise to set the password from the secret in
the seeding script, not in Terraform.

**References**
- Secret Manager overview: <https://cloud.google.com/secret-manager/docs/overview>
- Best practices: <https://cloud.google.com/secret-manager/docs/best-practices>
- Cloud Run secrets: <https://cloud.google.com/run/docs/configuring/services/secrets>
- Secret Manager add-on for GKE: <https://docs.cloud.google.com/secret-manager/docs/secret-manager-managed-csi-component>

---

## Identity-Aware Proxy (IAP, optional)

**What it is.** IAP puts an identity check in front of an application. Access depends on
*who you are* (the IAM role `iap.httpsResourceAccessor`), not on *where you connect
from*. This is Google's implementation of the zero-trust model (BeyondCorp).

**How this project will implement it.** The platform has no SSH hosts and no self-hosted
admin tools, so IAP isn't needed by default. If Adminer is added as an exercise, it sits
behind the load balancer with IAP on, so only my Google identity can open it.

**References**
- IAP overview: <https://cloud.google.com/iap/docs/concepts-overview>

---

## Audit logs and other guardrails

- **Cloud Audit Logs**: Admin Activity logs are always on and free. Data Access logs
  for Secret Manager will be enabled, so every secret read is recorded.
- **Uniform bucket-level access + public access prevention** on every bucket except
  the portfolio bucket, whose public read is intentional and documented.
- **Organization policies** (for example "no service account key creation", "no
  external IPs on VMs") are listed in the roadmap, because they need an organization.

**References**
- Cloud Audit Logs: <https://cloud.google.com/logging/docs/audit>
- Organization policy constraints: <https://cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints>
- Security foundations blueprint: <https://cloud.google.com/architecture/security-foundations>
