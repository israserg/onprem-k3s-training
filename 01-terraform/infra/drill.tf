resource "google_compute_firewall" "drill" {
  name          = "drill-allow-icmp"
  network       = google_compute_network.vpc.self_link
  source_ranges = ["10.10.0.0/24"]
  allow {
    protocol = "icmp"
  }
  allow {
    protocol = "udp"
  }
}
