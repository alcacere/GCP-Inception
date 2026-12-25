variable "network_name" {
  type        = string
  description = "Logical name of the network"
}

variable "region" {
  type        = string
  description = "Cloud provider region where the network is provisioned"
}

variable "run_egress_cidr" {
  type        = string
  default     = "10.10.0.0/24"
  description = "CIDR range reserved for workload egress"
}

variable "psa_address" {
  type        = string
  default     = "10.20.0.0"
  description = "IPv4 address allocated for Private Service Access"
}

variable "psa_prefix_length" {
  type        = number
  default     = 16
  description = "Prefix length for Private Service Access range"
}