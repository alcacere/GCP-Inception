# 0009 · Drop the Compute Engine rehost phase

**Status:** Accepted (2026-12-02). Supersedes [0002](0002-phased-migration.md).

## Context
The first plan ran the original Docker Compose stack on a Compute Engine VM before
moving to managed services. A practising cloud engineer reviewed it and pointed out
that containers should go to a container platform directly. A VM running Compose is
very close to the project I already have.

## Decision
There is no Compute Engine phase. The application goes from the local Inception stack
straight to Cloud Run and Cloud SQL. The local stack is the migration source and stays
available as the fallback until the new platform is verified.

This also retires two details in older records: the Packer image mentioned in
[0001](0001-terraform-for-iac.md), and the Phase 1 compose file mentioned in
[0005](0005-retire-ftp.md). Their main decisions still stand.

## Alternatives considered
- **Keep the phase.** More IaaS practice, at the cost of Packer, a VM module, disk
  snapshots and a second data migration.
- **Keep a small VM lab.** Covers exam topics, but adds something to the repository that
  the platform doesn't use.

## Consequences
- Less to build, patch and pay for, and a clearer story.
- The project no longer practises VMs, disks, snapshots, images or SSH through IAP.
  The Associate Cloud Engineer exam covers these, so they must be studied separately.
- The measured comparison becomes Cloud Run vs GKE ([0011](0011-gke-autopilot-as-second-runtime.md)).
