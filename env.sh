#unset alien variables
unset $(env | grep -oE '^(AWS_|AZURE_|ARM_|TF_VAR_|CLOUDSDK_|GCP_|GOOGLE_)[A-Za-z0-9_]*' | cut -d= -f1);
# Shared variables. Load once per terminal (do NOT execute it):  source ~/work/onprem-k3s-training/env.sh
# Project ID is globally unique and can never be reused after deletion.
export GCP_PROJECT_ID=k3s-training-7f3a9c
export GCP_REGION=europe-west1
export GCP_ZONE=europe-west1-b
export CLOUDSDK_CORE_PROJECT=$GCP_PROJECT_ID
export CLOUDSDK_COMPUTE_REGION=$GCP_REGION
export CLOUDSDK_COMPUTE_ZONE=$GCP_ZONE
export TF_VAR_project_id=$GCP_PROJECT_ID
export TF_VAR_region=$GCP_REGION
export TF_VAR_zone=$GCP_ZONE
export TFSTATE_BUCKET=$GCP_PROJECT_ID-tfstate
echo "GCP: account=$(gcloud config get-value account 2>/dev/null) project=$GCP_PROJECT_ID zone=$GCP_ZONE"
