resource "google_service_account" "sa_build_plan" {
  account_id   = "sa-build-plan"
  display_name = "sa-build-plan"
}

resource "google_service_account" "sa_build_deploy" {
  account_id   = "sa-build-deploy"
  display_name = "sa-build-deploy"
}

resource "google_project_iam_member" "deploy_roles" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/run.admin",
    "roles/compute.networkAdmin",
    "roles/cloudsql.admin",
    "roles/secretmanager.admin",
    "roles/dns.admin",
    "roles/certificatemanager.owner",
    "roles/monitoring.admin",
    "roles/iam.serviceAccountAdmin",
    "roles/resourcemanager.projectIamAdmin"
  ])
  project = var.project_id
  role    = each.key
  member  = "serviceAccount:${google_service_account.sa_build_deploy.email}"
}

resource "google_storage_bucket_iam_member" "plan_state_render" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.sa_build_plan.email}"
}

resource "google_storage_bucket_iam_member" "deploy_state_admin" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.sa_build_deploy.email}"
}

resource "google_artifact_registry_repository_iam_member" "deploy_registry_writer" {
  location   = google_artifact_registry_repository.inception.location
  repository = google_artifact_registry_repository.inception.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.sa_build_deploy.email}"
}

resource "google_project_iam_member" "plan_roles" {
  for_each = toset([
    "roles/viewer",
    "roles/logging.logWriter",
    "roles/iam.securityReviewer",
  ])
  project = var.project_id
  role    = each.key
  member  = "serviceAccount:${google_service_account.sa_build_plan.email}"
}

data "google_project" "current" {

}

resource "google_project_iam_member" "cloud_build_secret_admin" {
  project = var.project_id
  role    = "roles/secretmanager.admin"
  member  = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-cloudbuild.iam.gserviceaccount.com"
}

resource "google_cloudbuild_trigger" "builder_trigger" {
  name            = "pr-plan"
  location        = var.region
  service_account = google_service_account.sa_build_plan.id
  filename        = "cloudbuild/pr.yaml"
  repository_event_config {
    repository = "projects/${var.project_id}/locations/${var.region}/connections/github/repositories/GCP-Inception"
    pull_request {
      branch          = "^main$"
      comment_control = "COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY"
    }
  }
}