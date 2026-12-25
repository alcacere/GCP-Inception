variable "secrets_id" {
  type    = list(string)
  default = ["db-password", "wp-admin-password"]
}

variable "accessor_sa_email" {
  type = string
}