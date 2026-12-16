output "name" {
  description = "Instance name"
  value       = google_compute_instance.this.name
}

output "public_ip" {
  description = "Ephemeral external IP. Empty while the VM is stopped (GCP releases it)."
  value       = google_compute_instance.this.network_interface[0].access_config[0].nat_ip
}

output "private_ip" {
  description = "Internal IP in the subnet. Stable across stop/start; k3s binds to it (--node-ip)."
  value       = google_compute_instance.this.network_interface[0].network_ip
}
