resource "google_storage_bucket" "name" {
  name = "${var.project_id}-tfstate"
  location = var.region
  uniform_bucket_level_access =  true
  public_access_prevention = "enforced"
  versioning {
	enabled = true
  }
  lifecycle_rule {
	condition {
		num_newer_versions = 5
	}
	action {
	  type = "Delete"
	}
  }
}