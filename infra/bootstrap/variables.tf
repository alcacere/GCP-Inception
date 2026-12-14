variable "project_id" {
  description = "The ID of the GCP project"
  type        = string
}

variable "region" {
  description = "Default region"
  type        = string
  default     = "europe-west1"
}