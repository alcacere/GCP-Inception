# 0012 · Native Cloud Monitoring dashboards instead of Grafana

**Status:** Accepted (2026-12-02). Supersedes [0008](0008-grafana-replaces-blackbox.md).

## Context
Cloud Monitoring and Cloud Logging already collect, probe and alert
([0007](0007-cloud-monitoring-over-self-hosted-prometheus.md)). Grafana was added only
to display the data. The reviewer recommended cloud-native services over importing an
external tool, and Grafana's login through the IAP header had not been validated.

## Decision
Remove Grafana. Dashboards are Cloud Monitoring dashboards, stored as JSON in
`infra/modules/observability/dashboards/` and applied with the Terraform resource
`google_monitoring_dashboard`. Log Analytics and Error Reporting cover log queries and
error grouping.

## Alternatives considered
- **Keep Grafana.** A portable skill, but one more image, service, service account and
  access path to run and secure.
- **Dashboards built by hand in the console.** Fast, but not reviewed or reproducible.

## Consequences
- Nothing to build, patch or scan for monitoring, and access is plain IAM.
- Dashboards stay in git. Console edits show up as drift in the next plan.
- The dashboards only work on GCP, and the project no longer shows Grafana experience.
