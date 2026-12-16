resource "google_compute_instance" "this" {
  name                      = var.name
  machine_type              = var.machine_type
  tags                      = ["k3s"]
  allow_stopping_for_update = true # lets Terraform resize (machine_type) by stopping and restarting the VM
  boot_disk {
    initialize_params {
      image = var.image
      size  = var.boot_disk_size
      type  = var.boot_disk_type
    }
  }
  network_interface {
    subnetwork = var.subnetwork_id
    access_config {} # ephemeral public IP
  }
  metadata = { ssh-keys = "${var.ssh_user}:${var.ssh_key}" }

  lifecycle {
    # The image comes from a data source that follows the image FAMILY, which moves with every Rocky release.
    # A newer image must not recreate a running VM (OS updates come from dnf, not from replacing the VM).
    ignore_changes = [boot_disk[0].initialize_params[0].image]
  }
}

