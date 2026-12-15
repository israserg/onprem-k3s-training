locals {
  ssh_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

# Rocky Linux 9 = RHEL-compatible (free; RHEL images carry a license surcharge)
data "google_compute_image" "rocky" {
  project = "rocky-linux-cloud"
  family  = "rocky-linux-9-optimized-gcp"
}

resource "google_compute_instance" "server" {
  name         = "k3s-server-1"
  machine_type = var.machine_type
  tags         = ["k3s"]
  allow_stopping_for_update = true # lets Terraform resize (machine_type) by stopping and restarting the VM
  boot_disk {
    initialize_params {
      image = data.google_compute_image.rocky.self_link
      size  = 30
      type  = "pd-balanced"
    }
  }
  network_interface {
    subnetwork = google_compute_subnetwork.nodes.id
    access_config {} # ephemeral public IP
  }
  metadata = { ssh-keys = "${var.ssh_user}:${local.ssh_key}" }
}

resource "google_compute_instance" "agent" {
  count        = var.agent_count
  name         = "k3s-agent-${count.index + 1}"
  machine_type = var.machine_type
  tags         = ["k3s"]
  allow_stopping_for_update = true # lets Terraform resize (machine_type) by stopping and restarting the VM
  boot_disk {
    initialize_params {
      image = data.google_compute_image.rocky.self_link
      size  = 30
      type  = "pd-balanced"
    }
  }
  network_interface {
    subnetwork = google_compute_subnetwork.nodes.id
    access_config {}
  }
  metadata = { ssh-keys = "${var.ssh_user}:${local.ssh_key}" }
}

# Downstream cluster for the Rancher "import" exercise: a SEPARATE single-node k3s, never joined to the main cluster.
resource "google_compute_instance" "downstream" {
  name         = "k3s-ds-1"
  machine_type = var.downstream_machine_type
  tags         = ["k3s"]
  allow_stopping_for_update = true
  boot_disk {
    initialize_params {
      image = data.google_compute_image.rocky.self_link
      size  = 30
      type  = "pd-balanced"
    }
  }
  network_interface {
    subnetwork = google_compute_subnetwork.nodes.id
    access_config {}
  }
  metadata = { ssh-keys = "${var.ssh_user}:${local.ssh_key}" }
}

# Terraform -> Ansible hand-off: generate the inventory
resource "local_file" "inventory" {
  filename = "${path.module}/../../02-ansible/inventory.yml"
  content = yamlencode({
    k3s_cluster = {
      children = {
        server = { hosts = { (google_compute_instance.server.name) = {
          ansible_host = google_compute_instance.server.network_interface[0].access_config[0].nat_ip
          k3s_node_ip  = google_compute_instance.server.network_interface[0].network_ip
        } } }
        agent = { hosts = { for i in google_compute_instance.agent : i.name => {
          ansible_host = i.network_interface[0].access_config[0].nat_ip
          k3s_node_ip  = i.network_interface[0].network_ip
        } } }
      }
      vars = { ansible_user = var.ssh_user }
    }
    # Top-level group, deliberately NOT under k3s_cluster, so site.yml never touches it.
    downstream = {
      hosts = { (google_compute_instance.downstream.name) = {
        ansible_host = google_compute_instance.downstream.network_interface[0].access_config[0].nat_ip
        k3s_node_ip  = google_compute_instance.downstream.network_interface[0].network_ip
      } }
      vars = { ansible_user = var.ssh_user }
    }
  })
}
