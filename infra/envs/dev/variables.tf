variable "project_id" {
  description = "GCP Project ID"
  type        = string
}

variable "region" {
  description = "Default Region"
  type        = string
  default     = "europe-west1"
}

variable "env" {
  description = "env"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "prod"], var.env)
    error_message = "env must be either \"dev\" or \"prod\"."
  }
}