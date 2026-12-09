output "server_public_ip" { value = google_compute_instance.server.network_interface[0].access_config[0].nat_ip }
output "agent_public_ips" { value = [for i in google_compute_instance.agent : i.network_interface[0].access_config[0].nat_ip] }
output "ssh_server" { value = "ssh ${var.ssh_user}@${google_compute_instance.server.network_interface[0].access_config[0].nat_ip}" }
