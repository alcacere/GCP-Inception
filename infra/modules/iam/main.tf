resource "google_service_account.wordpress" "sa_wordpress" {
  account_id = "sa-wordpress"
  display_name = "Wordpress Cloud Run Service Account"
}

resource "google_project_iam_member.deploy_act_as_worpress" "deploy_act_as_worpress" {
  service_account_id = google_service_account.wordpress.name
  role = "roles/iam.serviceAccountUser"
  member = "serviceAccount:${var.deploy_sa_email}"
}