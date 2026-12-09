# 12 · Operations Runbook

> Planned procedures. Each command is checked and corrected while its phase is
> implemented. `${PROJECT}`, `${REGION}` and `${DOMAIN}` come from `infra/envs/<env>/terraform.tfvars`.

## Manual prerequisites (the only steps outside code)

1. A Google account with a Cloud Billing account (free trial if available).
2. A domain name, with its NS records pointed at Cloud DNS after the first apply.
3. Local tools: `gcloud`, `terraform` (or `tofu`), `docker`, `make`.
4. `gcloud auth login` and `gcloud auth application-default login`.

## Deploy from a fresh clone

```sh
make bootstrap ENV=dev     # APIs, state bucket, Artifact Registry, build SAs, triggers
make secrets   ENV=dev     # generate values locally → Secret Manager (never written to disk)
make apply     ENV=dev     # everything else
make push && make deploy   # images by digest → Cloud Run (from Phase 2, the pipeline does this)
make smoke                 # verification checks below
```

## Verification checklist

### Edge and TLS
```sh
curl -sI https://${DOMAIN}/ | head -1                              # HTTP/2 200
openssl s_client -connect ${DOMAIN}:443 -tls1_1 </dev/null          # must FAIL
openssl s_client -connect ${DOMAIN}:443 -tls1_2 </dev/null | grep -E 'Protocol|Verify return code: 0'
curl -s --max-time 5 http://${DOMAIN}/ ; echo "exit=$?"             # must fail: no :80
gcloud compute ssl-policies describe inception-ssl --format='value(minTlsVersion,profile)'
```

### Nothing is reachable except the load balancer
```sh
# The Cloud Run URL refuses direct traffic (ingress = internal-and-cloud-load-balancing)
curl -s -o /dev/null -w '%{http_code}\n' "$(gcloud run services describe wordpress \
  --region ${REGION} --format='value(status.url)')"                 # 404 expected

# Cloud SQL has no public IP
gcloud sql instances describe inception-dev-sql \
  --format='value(settings.ipConfiguration.ipv4Enabled)'           # False

# There are no VMs of my own with a public IP
gcloud compute instances list --filter='networkInterfaces.accessConfigs.natIP:*'   # empty
```

### Identity and secrets
```sh
for sa in $(gcloud iam service-accounts list --format='value(email)'); do
  gcloud iam service-accounts keys list --iam-account "$sa" --managed-by=user
done                                                                # no keys listed
gcloud builds triggers list --region ${REGION} \
  --format='table(name,serviceAccount)'                             # every trigger names its own SA
gcloud run services describe wordpress --region ${REGION} --format=yaml \
  | grep -iE 'password|secret'          # only secret *references*, never values
terraform -chdir=infra/envs/dev show -json | grep -c '"secret_data"' # 0
```

### WAF
```sh
curl -s -o /dev/null -w '%{http_code}\n' "https://${DOMAIN}/?id=1%27%20OR%201=1--"  # 403
```

### Resilience
```sh
# Rollback: send traffic back to the previous revision
gcloud run services update-traffic wordpress --region ${REGION} --to-revisions=<prev>=100

# Data survives a full redeploy of the compute layer
terraform -chdir=infra/envs/dev apply -replace='module.wordpress.google_cloud_run_v2_service.this'
```

## Day-2 operations

| Task | Command / procedure |
|---|---|
| Follow logs | `gcloud beta run services logs tail wordpress --region ${REGION}` |
| Change a dashboard | Edit in the console → copy its JSON → commit to `infra/modules/observability/dashboards/` → PR → apply |
| Follow a build | `gcloud builds log --stream <build-id> --region ${REGION}` |
| Approve an infrastructure change | Cloud Build → History → *Approve*, or `gcloud builds approve <build-id>` |
| Database shell | Cloud SQL Studio (console), or `gcloud sql connect` through the Auth Proxy |
| Rotate a secret | `make secrets ROTATE=db-password` → new version → update the DB user → new Cloud Run revision → disable the old version |
| Restore the database to a point in time | `gcloud sql instances clone inception-dev-sql inception-dev-sql-restore --point-in-time=<RFC3339>` |
| Restore an upload | `gcloud storage ls -a gs://…-uploads/<path>` → copy the wanted generation back |
| Scale to zero for the night | `min-instances=0` is the default for Cloud Run. Cloud SQL: `gcloud sql instances patch inception-dev-sql --activation-policy=NEVER` |

## Teardown (cost safety net)

```sh
make destroy ENV=dev     # terraform destroy for envs/dev
# Bootstrap resources (state bucket, build SAs, triggers) stay on purpose. Remove them with:
make destroy-bootstrap   # asks for confirmation
# Or, the nuclear option: shut the whole project down (30-day recovery window)
gcloud projects delete ${PROJECT}
```

Then check the **Billing → Reports** page the next day, filtered by the `project=inception` label.

## Troubleshooting

| Symptom | Likely cause | Check |
|---|---|---|
| Certificate stuck in `PROVISIONING` | DNS doesn't point at the LB yet, or the DNS authorization record is missing | `dig +short ${DOMAIN}`, `gcloud certificate-manager certificates describe` |
| 502 from the LB | Cloud Run revision failed to start | Revision logs, the startup probe, `PORT` mismatch |
| WordPress "Error establishing a database connection" | VPC egress not configured, wrong private IP, missing `cloudsql.client`, wrong password version | Revision env/secret config, Cloud SQL logs |
| `PERMISSION_DENIED` in a build | The build SA is missing a role, or `iam.serviceAccountUser` on the workload SA | Build log, the trigger's `serviceAccount`, the SA's IAM bindings |
| Creating a trigger fails with `INVALID_ARGUMENT` | No service account was set on the trigger | Set `service_account` in the Terraform trigger resource |
| Smoke test fails but the revision is healthy | The `preview` tag or its NEG points at the wrong revision | `gcloud run services describe wordpress`, the URL map |
| `terraform apply` hangs on lock | A previous run was interrupted | `terraform force-unlock <id>` (only after confirming nothing is running) |
| Uploads disappear | Written outside the mounted path | Check `wp-content/uploads` is the mount point |
| Unexpected charges | A forgotten resource or toggle | Billing report grouped by SKU and label |
