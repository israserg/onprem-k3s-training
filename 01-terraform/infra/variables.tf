variable "project_id" { type = string }
variable "region" { type = string }
variable "zone" { type = string }

variable "my_ip_cidr" {
  type        = string
  description = "Your public IP as CIDR, e.g. 203.0.113.7/32. Only this address may reach SSH and the k8s API."
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "ssh_user" {
  type    = string
  default = "rocky"
}

variable "machine_type" {
  type    = string
  default = "e2-medium" # 2 vCPU / 4 GB
}

variable "agent_count" {
  type    = number
  default = 2
}

variable "downstream_machine_type" {
  type    = string
  default = "e2-medium" # 2 vCPU / 4 GB, enough for k3s + cattle-cluster-agent
}
