resource "google_secret_manager_secret.this" "secret_manager" {
	for_each = toset(var.secrets_id)
	secret_id = each.key
	replication {
		auto { }
	}
}

resource "google_secret_manager_secret_iam_member.accessor" "iam_member_accessor" {
	for_each = google_secret_manager_secret.this
	role = "roles/secretmanager.secretAccessor"
	member = "serviceAccount:${var.accessor_sa_email}"
}