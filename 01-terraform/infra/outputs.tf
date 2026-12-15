output "server_public_ip" { value = module.server.public_ip }
output "agent_public_ips" { value = [for m in module.agent : m.public_ip] }
output "ssh_server" { value = "ssh ${var.ssh_user}@${module.server.public_ip}" }
