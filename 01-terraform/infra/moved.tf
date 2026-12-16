moved {
  from = google_compute_instance.server
  to   = module.server.google_compute_instance.this
}

moved {
  from = google_compute_instance.agent[0]
  to   = module.agent["k3s-agent-1"].google_compute_instance.this
}

moved {
  from = google_compute_instance.agent[1]
  to   = module.agent["k3s-agent-2"].google_compute_instance.this
}

moved {
  from = google_compute_instance.downstream
  to   = module.downstream.google_compute_instance.this
}
