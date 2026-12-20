module "network" {
  source       = "../../modules/network"
  network_name = "inception-${var.env}-vpc"
  region       = var.region
}