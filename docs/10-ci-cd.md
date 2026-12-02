# 10 · CI/CD: Cloud Build, Cloud Deploy, GitHub Actions

The original project's roadmap listed a CI pipeline with linting, image builds and a
smoke test, plus "publish versioned images to a registry, and deploy by digest". This
page is that roadmap item on GCP. The choice of tools is in
[ADR 0010](adr/0010-cloud-build-for-delivery.md).

---

## Pipeline design

Two systems, split by one question: **does this step need access to GCP?**

```
GitHub (code and pull requests)
  │
  ├── GitHub Actions: no GCP credentials
  │     shellcheck · hadolint · terraform fmt/validate · tflint · trivy config · gitleaks
  │
  └── Cloud Build GitHub App ──► Cloud Build triggers
        │
        ├── PR            (sa-build-plan, read-only)
        │     docker build → trivy image → terraform plan → status check on the PR
        │
        ├── main: infra/  (sa-build-deploy, manual approval)
        │     terraform plan → terraform apply
        │
        └── main: srcs/   (sa-build-deploy)
              build    docker build → trivy image → push (git SHA tag + provenance)
              deploy   Cloud Run revision by digest, no traffic, tag "preview"
              smoke    make smoke against https://preview.${DOMAIN}
              promote  100 % of traffic to the new revision
              failure  traffic never moved → alert

Phase 3:  the same digests ──► Cloud Deploy ──► GKE dev ──approval──► GKE prod
```

**Principles**
- **The same artifact moves forward.** Images are built once and promoted by digest,
  never rebuilt for each environment or platform.
- **Plan in pull requests, apply after merge.** Every infrastructure change is reviewed
  as a plan before it runs.
- **Two build identities.** Pull requests can only read. Only the `main` triggers run
  with deploy rights.
- **Deploy with no traffic, test, then promote.** A cheap blue/green pattern.

---

## Cloud Build

**What it is.** Google's managed CI/CD service. A build is a list of steps, each running
in a container, defined in a YAML file. **Triggers** start builds from GitHub events.
Cloud Build builds and deploys containers. It doesn't host them: they run on Cloud Run
or GKE.

**Why here.** It runs inside the project as a service account, so no key or external
identity is needed. It works directly with Artifact Registry and Cloud Deploy, and it is
part of the Google Cloud certifications.

**How this project will implement it**

```yaml
# cloudbuild/build.yaml (shortened)
steps:
  - id: build-wordpress
    name: gcr.io/cloud-builders/docker
    args: [build, -t, '${_REPO}/wordpress:$COMMIT_SHA', srcs/requirements/wordpress]
  - id: scan-wordpress
    name: aquasec/trivy:<pinned-version>
    args: [image, --severity, 'HIGH,CRITICAL', --exit-code, '1', '${_REPO}/wordpress:$COMMIT_SHA']
images: ['${_REPO}/wordpress:$COMMIT_SHA']
options:
  logging: CLOUD_LOGGING_ONLY
  requestedVerifyOption: VERIFIED      # generate build provenance
```

Details that matter:

- **Never the default service account.** In new projects, builds run by default as the
  Compute Engine default account, which can hold very broad rights. Every trigger names
  its own account ([05](05-identity-and-security.md)).
- **Pull requests run code from the pull request.** Someone can edit the build file in
  their own PR. That is why `sa-build-plan` is read-only with no access to secret
  values, and why outside contributors need a `/gcbrun` comment from me.
- **Build and deploy are separate builds.** Images listed under `images:` are pushed
  after all steps finish, and that is when provenance is recorded. The deploy build
  starts from the success message on the `cloud-builds` Pub/Sub topic.
- **The private database isn't reachable from the default pool.** Database tasks, such
  as the migration check and the restore test, run as **Cloud Run jobs** with Direct VPC
  egress, started with `gcloud run jobs execute --wait`.
- **Smoke tests go through the load balancer.** The service refuses direct `*.run.app`
  traffic, so the preview revision gets its own hostname: a serverless NEG that points
  at the `preview` tag ([07](07-edge-load-balancing-tls.md)).
- **Terraform and the pipeline don't fight over the image.** Terraform owns the service
  and ignores changes to the image and traffic fields, which belong to the pipeline.

**References**
- Cloud Build overview: <https://cloud.google.com/build/docs/overview>
- Connect to GitHub: <https://cloud.google.com/build/docs/automating-builds/github/connect-repo-github>
- User-specified service accounts: <https://docs.cloud.google.com/build/docs/securing-builds/configure-user-specified-service-accounts>
- Default service account change: <https://docs.cloud.google.com/build/docs/cloud-build-service-account-updates>
- Approve builds: <https://cloud.google.com/build/docs/securing-builds/gate-builds-on-approval>
- Build provenance: <https://cloud.google.com/build/docs/securing-builds/generate-validate-build-provenance>
- Deploy to Cloud Run: <https://cloud.google.com/build/docs/deploying-builds/deploy-cloud-run>
- Cloud Run jobs: <https://cloud.google.com/run/docs/create-jobs>

---

## Cloud Deploy (Phase 3)

**What it is.** A managed continuous-delivery service. A **delivery pipeline** lists
**targets** in order. A **release** is a fixed set of manifests and image digests, and it
is **promoted** from one target to the next. It uses Skaffold to render manifests.

**Why here.** Cloud Run has revisions and traffic splitting built in, so it needs no
extra tool. On Kubernetes, Cloud Deploy provides promotion, approval and rollback.

**How this project will implement it.** Cloud Build creates the release with
`gcloud deploy releases create`, passing the digests already running on Cloud Run. The
targets are the `dev` and `prod` namespaces of one Autopilot cluster, and `prod` needs
approval. Rollback is `gcloud deploy targets rollback`.

**References**
- Cloud Deploy overview: <https://cloud.google.com/deploy/docs/overview>
- Deploy to GKE: <https://cloud.google.com/deploy/docs/deploy-app-gke>

---

## GitHub Actions (lint only)

**What it is.** GitHub's built-in CI. Here it gives fast feedback on pull requests and
nothing else.

**How this project will implement it.** One workflow, `.github/workflows/lint.yml`, with
`permissions: contents: read`, no secrets, and third-party actions pinned to a full
commit SHA. Branch protection requires both this workflow and the Cloud Build check.

**The alternative.** Teams that deploy from GitHub Actions should use Workload Identity
Federation instead of service account keys. The earlier design is kept in
[ADR 0006](adr/0006-keyless-ci-with-wif.md).

**References**
- Security hardening for GitHub Actions: <https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions>
- Workload Identity Federation with deployment pipelines: <https://cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines>

---

## Scanning and supply chain

| Check | Tool | Runs in | Catches |
|---|---|---|---|
| Shell scripts | ShellCheck | GitHub Actions | Quoting bugs, POSIX issues |
| Dockerfiles | hadolint | GitHub Actions | Unpinned packages, root user |
| Terraform | `fmt`, `validate`, tflint | GitHub Actions | Style, typos, invalid values |
| IaC and Kubernetes misconfigurations | Trivy `config` | GitHub Actions | Public buckets, SQL with a public IP, privileged pods |
| Committed secrets | gitleaks | GitHub Actions | Keys or passwords in a diff |
| Image CVEs | Trivy `image` | Cloud Build | Vulnerable OS packages and libraries |
| Provenance | Cloud Build | Cloud Build | Shows which build and commit produced an image |
| (stretch) Admission | Binary Authorization | Cloud Run, GKE | Deploying an image Cloud Build didn't build |

**References**
- Trivy: <https://trivy.dev/latest/docs/>
- hadolint: <https://github.com/hadolint/hadolint>
- ShellCheck: <https://www.shellcheck.net/>
- gitleaks: <https://github.com/gitleaks/gitleaks>
- SLSA framework: <https://slsa.dev/>
- Binary Authorization: <https://cloud.google.com/binary-authorization/docs/overview>
