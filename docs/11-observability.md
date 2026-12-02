# 11 · Observability: Cloud Logging, Cloud Monitoring, SLOs, Dashboards

## Why it changes and what stays the same

The original stack monitored itself **from the outside, like a user**: Blackbox
Exporter probed HTTPS, TLS versions, certificate expiry and TCP ports, and Prometheus
stored the results and evaluated alerts. That idea stays. The tools become Google
Cloud's own services, for collecting and alerting
([ADR 0007](adr/0007-cloud-monitoring-over-self-hosted-prometheus.md)) and for dashboards
([ADR 0012](adr/0012-native-monitoring-dashboards.md)). There is no monitoring container to run.

The split of responsibilities:

```
  Uptime checks (several regions) ────────────┐
  Cloud Run / Cloud SQL / LB / GKE metrics ───┼──► Cloud Monitoring ──► alert policies, SLOs ──► email
  Log-based metrics ──────────────────────────┘          │
        ▲                                                └──► dashboards (JSON in git, Terraform)
        │
  Cloud Logging ◄── containers, load balancer, audit logs
        └──► Log Analytics (SQL), Error Reporting
```

| Original | GCP | Notes |
|---|---|---|
| Blackbox `https_2xx` probe | **Uptime check** (HTTPS) | Runs from several regions, not from inside the same network |
| Certificate expiry from the probe | Uptime check SSL certificate validation + an expiry alert | |
| Blackbox `tls_old` negative test | `make smoke` (`openssl s_client -tls1_1` must fail) | Uptime checks can't assert that something *fails* |
| Blackbox `tcp_connect` probes | Not needed. Cloud SQL and Memorystore have no public port and report their own health metrics | |
| Prometheus TSDB | Cloud Monitoring metrics | System metrics for Cloud Run, Cloud SQL and the LB are automatic |
| Prometheus web UI at `/prometheus/` | **Cloud Monitoring dashboards** | Opened in the Google Cloud console, access controlled by IAM |
| `alerts.yml` | **Alert policies** (Terraform) | Notification channel: email (Slack optional) |
| PromQL | Monitoring Query Language is deprecated. **PromQL is supported in Cloud Monitoring** | My original queries are still useful |
| `docker logs` | **Cloud Logging** | Container stdout/stderr, LB request logs, audit logs |

---

## Cloud Logging

**What it is.** Central log storage. Every Cloud Run and GKE container's stdout/stderr, every
load balancer request (if logging is on for the backend service), every Cloud SQL
error log, and every admin API call (audit logs) end up here. Logs are queried with
the Logging query language and routed by **sinks** to buckets, BigQuery or Pub/Sub.

**How this project will implement it**
- Containers log **structured JSON** to stdout where possible (NGINX `log_format`
  with `escape=json`), so fields like `status` and `latency` can be queried.
- LB request logging on, with a sample rate to control cost.
- **Log-based metrics** for things that aren't metrics yet, for example the count of
  Cloud Armor denials or WordPress PHP fatal errors.
- Retention: the default bucket retention. Longer retention costs money.

```text
# Example queries
resource.type="cloud_run_revision" AND resource.labels.service_name="wordpress" AND severity>=ERROR
resource.type="http_load_balancer" AND jsonPayload.enforcedSecurityPolicy.outcome="DENY"
protoPayload.serviceName="secretmanager.googleapis.com"   # who read which secret
```

**References**
- Cloud Logging overview: <https://cloud.google.com/logging/docs/overview>
- Logging query language: <https://cloud.google.com/logging/docs/view/logging-query-language>
- Log-based metrics: <https://cloud.google.com/logging/docs/logs-based-metrics>
- Cloud Run known issues (reserved paths): <https://docs.cloud.google.com/run/docs/known-issues>
- Structured logging: <https://cloud.google.com/logging/docs/structured-logging>

---

## Cloud Monitoring: uptime checks and alerting

**Uptime checks** send HTTP(S)/TCP requests to a public endpoint from several regions
around the world, and record availability and latency.

**Planned checks**

| Check | Target | Asserts |
|---|---|---|
| `site-https` | `https://${DOMAIN}/` | 200, content contains the site title, valid certificate |
| `site-health` | `https://${DOMAIN}/health` | 200 (the NGINX `/healthz` endpoint from the original project, independent of PHP. Renamed because Cloud Run reserves some paths ending in `z`) |
| `portfolio` | `https://${DOMAIN}/portfolio/` | 200 from the CDN |

**Planned alert policies** (all in Terraform, `modules/observability`)

| Alert | Condition | Original equivalent |
|---|---|---|
| Site down | Uptime check failing from ≥ 2 regions for 2 min | `probe_success == 0` |
| Certificate expiring | Less than 14 days until expiry | `probe_ssl_earliest_cert_expiry` |
| 5xx rate | LB 5xx ratio > 5 % for 5 min | — (new) |
| Cloud SQL resources | CPU > 80 % or disk > 85 % for 10 min | — (new) |
| SLO burn rate | Fast burn (see below) | — (new) |
| Budget | (Billing, see [13](13-cost-management.md)) | — |

**References**
- Uptime checks: <https://cloud.google.com/monitoring/uptime-checks>
- Alerting overview: <https://cloud.google.com/monitoring/alerts>
- PromQL in Cloud Monitoring: <https://cloud.google.com/monitoring/promql>
- Cloud Run metrics: <https://cloud.google.com/run/docs/monitoring>

---

## SLOs and error budgets

**What it is.** A **Service Level Indicator** (SLI) is a measurement, such as "the
fraction of requests that return non-5xx in under 1 s". A **Service Level Objective**
(SLO) is the target for it (99 % over 28 days). The **error budget** is the remaining
1 %. **Burn-rate alerts** fire when the budget is being used up too quickly, which is
more meaningful than alerting on every blip.

**How this project will implement it.** Cloud Monitoring *service monitoring* on the
Cloud Run service:

- Availability SLO: 99 % of requests are not 5xx, over a rolling 28 days.
- Latency SLO: 95 % of requests are faster than 1000 ms.
- Alert when the burn rate is > 10× over 1 hour (fast burn).

The targets are deliberately modest: a shared-core database and scale-to-zero can't
promise more, and *choosing a realistic SLO* is the point of the exercise.

**References**
- Service monitoring and SLOs: <https://cloud.google.com/stackdriver/docs/solutions/slo-monitoring>
- Google SRE workbook, implementing SLOs: <https://sre.google/workbook/implementing-slos/>
- Alerting on SLOs: <https://sre.google/workbook/alerting-on-slos/>

---

## Dashboards as code

**What it is.** Cloud Monitoring dashboards are JSON documents. The Terraform resource
`google_monitoring_dashboard` creates them from files, so they are reviewed and versioned
like the rest of the infrastructure.

**Why here.** It keeps the "everything lives in git" rule without running a dashboard
server. Access is plain IAM (`roles/monitoring.viewer`).

**How this project will implement it.** One JSON file per dashboard in
`infra/modules/observability/dashboards/`. To change one: edit it in the console, copy
its JSON, commit it, and let the pipeline apply it. Changes made only in the console show
up as drift in the next `terraform plan`.

| Dashboard | Panels |
|---|---|
| Platform overview | Uptime check status per region, certificate days left, LB requests and 5xx ratio, p50/p95 latency |
| Cloud Run | Instance count, startup latency, CPU and memory, requests per revision |
| Cloud SQL | CPU, memory, connections, disk usage, replication lag (if HA) |
| SLO | SLI over 28 days, remaining error budget, burn rate |
| Security | Cloud Armor allow/deny counts by rule, secret access events (log-based metrics) |
| Cost proxy | Cloud Run billable instance time, LB data processed (see [13](13-cost-management.md)) |
| GKE (Phase 3) | Pod CPU and memory against requests, restarts, replica count, Gateway latency |

**References**
- Cloud Monitoring dashboards: <https://cloud.google.com/monitoring/dashboards>
- Terraform `google_monitoring_dashboard`: <https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/monitoring_dashboard>

---

## Log Analytics and Error Reporting

**What it is.** **Log Analytics** runs SQL over the logs in an upgraded log bucket.
**Error Reporting** groups similar exceptions found in the logs and shows when each one
first and last appeared.

**How this project will implement it.** Log Analytics is enabled on the default log bucket.
A few saved queries answer real questions: the slowest URLs, the IPs Cloud Armor blocks
most, and who read which secret. PHP errors are logged in a format Error Reporting recognizes.

**References**
- Log Analytics: <https://cloud.google.com/logging/docs/log-analytics>
- Error Reporting: <https://cloud.google.com/error-reporting/docs>

---

## Optional: Managed Service for Prometheus

To show continuity with the original project, Google Cloud Managed Service for
Prometheus can collect Prometheus metrics and evaluate the original PromQL rules. Managed
collection is built into GKE Autopilot, so this fits Phase 3's cluster. It is a Phase 4 item.

**References**
- Managed Service for Prometheus: <https://cloud.google.com/stackdriver/docs/managed-prometheus>
