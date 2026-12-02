# 0010 · Cloud Build delivers, GitHub Actions only lints

**Status:** Accepted (2026-12-02). Supersedes [0006](0006-keyless-ci-with-wif.md).

## Context
The first plan ran everything in GitHub Actions and reached GCP through Workload
Identity Federation. The reviewer recommended Cloud Build, Google's own CI/CD service.
Cloud Build runs inside the project as a service account, so no external identity has
to be trusted at all.

## Decision
- **GitHub Actions** runs linters and static scanners. It has no GCP access.
- **Cloud Build** does everything that touches GCP: image builds and scans,
  `terraform plan` and `apply`, and deployments.
- Every trigger names a dedicated service account: `sa-build-plan` for pull requests
  (read-only) and `sa-build-deploy` for `main`. The default account is never used.
- Pull requests from outside contributors need a `/gcbrun` comment before they build.
- `terraform apply` has its own trigger with manual approval.
- Builds use the default pool. Tasks that need the private database run as **Cloud Run
  jobs** with Direct VPC egress, started by the build.

## Alternatives considered
- **GitHub Actions + WIF.** Also keyless and more portable, but GCP has to trust an
  external identity provider, and a wrong attribute condition is a serious hole.
- **Cloud Build for linting too.** One system instead of two, but slower feedback and
  build minutes spent on checks that need no cloud access.
- **Cloud Build private pools.** They can reach the VPC, but the free build minutes
  apply only to the default pool.

## Consequences
- GitHub holds no credential, so a compromised workflow can't reach GCP directly.
- A pull request can change the build file it runs, so `sa-build-plan` must stay
  read-only and have no access to secret values.
- The Terraform plan is read in the build log, linked from the GitHub check.
- Pipeline definitions are specific to GCP.
