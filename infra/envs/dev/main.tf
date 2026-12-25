module "network" {
  source       = "../../modules/network"
  network_name = "inception-${var.env}-vpc"
  region       = var.region
}

module "iam" {
  source          = "../../modules/iam"
  deploy_sa_email = "sa-build-deploy@${var.project_id}.iam.gserviceaccount.com"
  project_id      = var.project_id
}

module "secrets" {
  source            = "../../modules/secrets"
  accessor_sa_email = module.iam.wordpress_sa_email
}