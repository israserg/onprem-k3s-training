resource "google_compute_network" "vpc" {
  name                    = "k3s-vpc"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.compute]
}

resource "google_compute_subnetwork" "nodes" {
  name          = "k3s-nodes"
  region        = var.region
  network       = google_compute_network.vpc.id
  ip_cidr_range = "10.10.0.0/24"
}

# Node <-> node: everything (VXLAN 8472/udp, kubelet 10250, etcd 2379-2380, NodePorts...)
resource "google_compute_firewall" "internal" {
  name          = "k3s-allow-internal"
  network       = google_compute_network.vpc.name
  source_ranges = ["10.10.0.0/24"]
  allow { protocol = "tcp" }
  allow { protocol = "udp" }
  allow { protocol = "icmp" }
}

# You -> nodes: SSH, the Kubernetes API and HTTP(S) ingress, from your IP only
resource "google_compute_firewall" "admin" {
  name          = "k3s-allow-admin"
  network       = google_compute_network.vpc.name
  source_ranges = [var.my_ip_cidr]
  target_tags   = ["k3s"]
  allow {
    protocol = "tcp"
    ports    = ["22", "6443", "80", "443"] # 80/443: Traefik ingress (Rancher UI), still only from my_ip_cidr
  }
}
