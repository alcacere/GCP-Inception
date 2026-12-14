resource "google_service_account" "sa_build_plan" {
	account_id = "sa-build-plan"
}

resource "google_service_account" "sa_build_deploy" {
	account_id = "sa-build-deploy"
}

