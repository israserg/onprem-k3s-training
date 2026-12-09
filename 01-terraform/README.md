# Phase 2: Terraform (VMs only; k3s itself is installed by Ansible)

```bash
source ~/work/onprem-k3s-training/env.sh
bash ~/work/onprem-k3s-training/01-terraform/bootstrap/bootstrap.sh
cd ~/work/onprem-k3s-training/01-terraform/infra
cp backend.hcl.example backend.hcl && cp terraform.tfvars.example terraform.tfvars   # then put your IP in terraform.tfvars
terraform init -backend-config=backend.hcl
terraform plan -out=tfplan
terraform apply tfplan
```
Result: VPC + subnet + 2 firewall rules + 3 Rocky 9 VMs, and `02-ansible/inventory.yml` generated.

Save money: stop the VMs between sessions (`gcloud compute instances stop k3s-server-1 k3s-agent-1 k3s-agent-2`).
Public IPs are ephemeral and change after a restart, so re-run `terraform apply -refresh-only` and then `terraform apply` to regenerate the inventory.
Teardown: `terraform destroy`, or delete the whole project.
