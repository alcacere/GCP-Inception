variable project_id {
	type = string
	description = "GCP project ID"
}

variable deploy_sa_email {
	type = string
	default = "serviceAccount:${google_service_account.sa_build_deploy.email}"
}

