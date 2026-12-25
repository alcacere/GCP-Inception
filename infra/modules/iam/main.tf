resource "google_service_account" "wordpress" {
  account_id   = "sa-wordpress"
  display_name = "Wordpress Cloud Run Service Account"
}

resource "google_service_account_iam_member" "deploy_act_as_worpress" {
  service_account_id = google_service_account.wordpress.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${var.deploy_sa_email}"
}

resource "google_project_iam_member" "wordpress_roles" {
  for_each = toset([
    "roles/cloudsql.client",
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
  ])
  project = var.project_id
  role    = each.key
  member  = "serviceAccount:${google_service_account.wordpress.email}"
}