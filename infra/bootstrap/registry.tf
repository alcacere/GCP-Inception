resource "google_artifact_registry_repository" "inception" {
  repository_id = "inception"
  location      = var.region
  format        = "DOCKER"
  depends_on    = [google_project_service.apis]
}

