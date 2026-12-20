terraform {
  required_version = ">= 1.10"
  backend "gcs" {
    bucket = "gcp-inception-dev-alcacere-tfstate"
    prefix = "envs/dev"
  }
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region

  default_labels = {
    project    = "inception"
    env        = "dev"
    phase      = "1"
    managed_by = "terraform"
  }
}
