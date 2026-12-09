terraform {
  required_version = ">= 1.9"
  required_providers {
    google = { source = "hashicorp/google", version = "~> 8.12" }
    local  = { source = "hashicorp/local", version = "~> 2.5" }
  }
  backend "gcs" {} # values from backend.hcl
}
