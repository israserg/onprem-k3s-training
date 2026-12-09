#!/usr/bin/env bash
# One-time: GCS bucket for Terraform state. Run: bash ~/work/onprem-k3s-training/01-terraform/bootstrap/bootstrap.sh
set -euo pipefail
source "$(dirname "$0")/../../env.sh" >/dev/null
gcloud storage buckets create "gs://$TFSTATE_BUCKET" --project="$GCP_PROJECT_ID" --location="$GCP_REGION" --uniform-bucket-level-access --public-access-prevention || echo "(already exists)"
gcloud storage buckets update "gs://$TFSTATE_BUCKET" --versioning
gcloud storage buckets describe "gs://$TFSTATE_BUCKET" --format="value(name,location,versioning_enabled)"
