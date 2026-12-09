# On-prem Kubernetes training: k3s on RHEL-like nodes + GitHub ARC runners (interview prep)

Goal: recreate a previous job's setup: k3s on Red Hat-family Linux, with Actions Runner Controller (ARC) runners as workers
for GitHub. "On-prem" is simulated by plain GCP VMs: no managed Kubernetes, no cloud LB, no cloud IAM.
Tooling: Terraform = VMs and network, Ansible = OS prep + k3s, Helm = ARC.

| Phase | What | Where |
|---|---|---|
| 1 | New GCP project, billing, APIs, SSH key | [01-setup.md](01-setup.md) |
| 2 | Terraform: VPC, firewall, 3x Rocky 9 VMs, Ansible inventory | [01-terraform/](01-terraform/) |
| 3 | Ansible: OS prep (SELinux, firewalld, nm-cloud-setup) + k3s | [02-ansible/](02-ansible/) |
| 4 | Cluster basics + ARC runners + a real workflow | [03-arc/](03-arc/) |
| 5 | Ops drills: upgrade, etcd/SQLite backup, node failure, HA (3 servers), vs kubeadm | later |
| 6 | Interview Q&A cheat sheet | later |

Topology: 1 server + 2 agents, e2-medium (2 vCPU/4 GB), Rocky Linux 9, europe-west1-b. Stop VMs when idle.
