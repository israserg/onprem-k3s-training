# Phase 1: Setup (single-line commands on purpose)

gcloud is already installed and logged in from the GCP training. Verify, then create a NEW project
(old ones are either deleted or the unnamed defaults; a fresh project = clean cost isolation and a one-command teardown).

```bash
source ~/work/onprem-k3s-training/env.sh
gcloud auth list
gcloud auth application-default print-access-token >/dev/null && echo ADC-ok
gcloud billing accounts list
gcloud projects create $GCP_PROJECT_ID --name="k3s training"
gcloud billing projects link $GCP_PROJECT_ID --billing-account=016397-9BEB0D-238CC0
gcloud auth application-default set-quota-project $GCP_PROJECT_ID
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com storage.googleapis.com compute.googleapis.com
gcloud compute images describe-from-family rocky-linux-9-optimized-gcp --project=rocky-linux-cloud --format="value(name)"
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N "" # only if you have no key yet
curl -4 ifconfig.me
```
If `ADC-ok` is missing run `gcloud auth application-default login`. The last-but-one check proves the Rocky image exists.
Then: `bash 01-terraform/bootstrap/bootstrap.sh`, and see 01-terraform/README.md.
