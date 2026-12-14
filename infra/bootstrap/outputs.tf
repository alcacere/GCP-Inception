output "tfstate_bucket" {
  value = google_storage_bucket.tfstate.name
}

output "atifact_registry" {
	value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.this.repository_id}"
}