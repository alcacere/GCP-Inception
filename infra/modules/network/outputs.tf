output "vpc_id" {
  value = google_compute_network.vpc.id
}

output "vpc_name" {
  value = google_compute_network.vpc.name
}

output "run_egress_subnet_id" {
  value = google_compute_subnetwork.run_egress_subnet.id
}

output "private_vpc_connection" {
  value = google_service_networking_connection.psa.id
}