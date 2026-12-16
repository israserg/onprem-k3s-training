locals {
  ssh_key     = trimspace(file(pathexpand(var.ssh_public_key_path)))
  agent_names = toset([for i in range(var.agent_count) : "k3s-agent-${i + 1}"]) # {"k3s-agent-1", "k3s-agent-2"}
}

# Rocky Linux 9 = RHEL-compatible (free; RHEL images carry a license surcharge)
data "google_compute_image" "rocky" {
  project = "rocky-linux-cloud"
  family  = "rocky-linux-9-optimized-gcp"
}

module "server" {
  source        = "./modules/k3s-vm"
  name          = "k3s-server-1"
  machine_type  = var.machine_type
  subnetwork_id = google_compute_subnetwork.nodes.id
  image         = data.google_compute_image.rocky.self_link
  ssh_user      = var.ssh_user
  ssh_key       = local.ssh_key
}

module "agent" {
  for_each      = local.agent_names
  source        = "./modules/k3s-vm"
  name          = each.key
  machine_type  = var.machine_type
  subnetwork_id = google_compute_subnetwork.nodes.id
  image         = data.google_compute_image.rocky.self_link
  ssh_user      = var.ssh_user
  ssh_key       = local.ssh_key
}

module "downstream" {
  source        = "./modules/k3s-vm"
  name          = "k3s-ds-1"
  machine_type  = var.downstream_machine_type
  subnetwork_id = google_compute_subnetwork.nodes.id
  image         = data.google_compute_image.rocky.self_link
  ssh_user      = var.ssh_user
  ssh_key       = local.ssh_key
}

# Terraform -> Ansible hand-off: generate the inventory
resource "local_file" "inventory" {
  filename = "${path.module}/../../02-ansible/inventory.yml"
  content = yamlencode({
    k3s_cluster = {
      children = {
        server = { hosts = { (module.server.name) = {
          ansible_host = module.server.public_ip
          k3s_node_ip  = module.server.private_ip
        } } }
        agent = { hosts = { for name, m in module.agent : name => {
          ansible_host = m.public_ip
          k3s_node_ip  = m.private_ip
        } } }
      }
      vars = { ansible_user = var.ssh_user }
    }
    # Top-level group, deliberately NOT under k3s_cluster, so site.yml never touches it.
    downstream = {
      hosts = { (module.downstream.name) = {
        ansible_host = module.downstream.public_ip
        k3s_node_ip  = module.downstream.private_ip
      } }
      vars = { ansible_user = var.ssh_user }
    }
  })
}
