# 08 Terraform drill: modules, moved blocks, import

Goal: be able to answer "do you know Terraform well?" with things you have done: refactor to a module WITHOUT
recreating anything, and bring an existing resource under management.

You run every command. `plan` is always safe. Read it before any `apply`.

## Safety rules (real VMs are in this state)

1. Back up the state first (keep it OUTSIDE the repo; it can contain secrets):
   `cd ~/work/onprem-k3s-training/01-terraform/infra && source ../../env.sh && terraform state pull > ~/tfstate-backup-$(date +%F).json`
2. Never apply while the plan shows `to destroy` or `must be replaced` for a VM. Stop and ask.
3. Do part 1 on a clean git state (commit first), so `git diff` shows exactly what you changed and `git checkout .` undoes it.

## Part 1: extract a module with `moved` blocks (the VMs must NOT be recreated)

Task: the three VM resources in compute.tf (`server`, `agent`, `downstream`) are copy-paste. Make one module.

1. Create `modules/k3s-vm/` with `main.tf`, `variables.tf`, `outputs.tf`.
   - Inputs: `name`, `machine_type`, `subnetwork_id`, `image`, `ssh_user`, `ssh_key`.
   - One resource, called `this`: `google_compute_instance.this`.
   - Outputs: `name`, `public_ip`, `private_ip`.
2. In compute.tf replace the three resources with module calls:
   `module "server"` (single), `module "agent"` with `for_each` (keys `k3s-agent-1`, `k3s-agent-2` built from `var.agent_count`),
   `module "downstream"`.
3. Update everything that referenced the old resources: `local_file.inventory`, outputs.tf.
4. Add `moved` blocks so Terraform knows nothing is new. Shape:
   ```hcl
   moved {
     from = google_compute_instance.server
     to   = module.server.google_compute_instance.this
   }
   moved {
     from = google_compute_instance.agent[0]     # count index
     to   = module.agent["k3s-agent-1"].google_compute_instance.this   # for_each key
   }
   ```
   Write one for every instance (also agent[1] and downstream).
5. `terraform init` (new module) then `terraform plan`.

**Pass criteria:** the plan says `0 to add, 0 to change, 0 to destroy` and lists each `has moved to`.
If it says `must be replaced`, a field differs from the old resource (name, tags, disk, metadata, labels). Fix the module until it matches.
The inventory file content must stay identical: `git diff` on the generated file is a good check (it is gitignored, so `diff` it against a copy made before).
Then `terraform apply` only moves state entries (nothing happens in GCP).

Questions: Why `moved` and not `terraform state mv`? (moved is code: reviewable, works for everyone's state, CI.)
What changes if you had used `count` in the module call instead of `for_each`?

## Part 2: import an existing resource

1. Create a firewall rule OUTSIDE Terraform (internal only, harmless):
   `source ~/work/onprem-k3s-training/env.sh && gcloud compute firewall-rules create drill-allow-icmp --network=k3s-vpc --allow=icmp --source-ranges=10.10.0.0/24 --project "$GCP_PROJECT_ID"`
2. Run `terraform plan`: it knows nothing about it (no drift shown for unmanaged things).
3. Import it the modern way. Add to a new file `drill.tf`:
   ```hcl
   import {
     to = google_compute_firewall.drill
     id = "projects/<your-project-id>/global/firewalls/drill-allow-icmp"
   }
   ```
   Then generate the config: `terraform plan -generate-config-out=generated.tf`. Read `generated.tf`, tidy it (remove defaults and computed fields), move the resource into drill.tf.
4. `terraform plan` until it says `1 to import, 0 to change`. Apply. Now it is in state.
5. Remove the `import` block (it is only needed once). `plan` again: no changes.

Drift drills:
- Change the rule outside: `gcloud compute firewall-rules update drill-allow-icmp --source-ranges=10.10.0.0/16 --project "$GCP_PROJECT_ID"`. `plan` shows the drift and wants to revert it. Apply, it reverts.
- Change the code (add `udp`), plan shows `~ update in place`. Compare with changing something that forces replacement (`name`): `-/+`.
- `terraform state rm google_compute_firewall.drill`, then plan: it wants to CREATE the rule again, which fails (already exists). Re-import to fix. This is what a lost or wrong state looks like.

Clean up: delete drill.tf resource and `terraform apply` (it destroys the rule), or `gcloud compute firewall-rules delete drill-allow-icmp`.

## Part 3 (free, no cloud): count vs for_each in a scratch directory

In `/tmp/...` or the scratchpad, NOT in infra/:
```hcl
variable "names" { default = ["a", "b", "c"] }
resource "local_file" "x" {
  count    = length(var.names)
  filename = "${path.module}/out-${var.names[count.index]}.txt"
  content  = var.names[count.index]
}
```
Apply, then remove "a" from the list and `plan`: with `count`, every file after it is replaced. Rewrite with `for_each = toset(var.names)`,
repeat: only "a" is destroyed. This is the reason to prefer for_each.

## State commands to try (read-only first)

`terraform state list`, `terraform state show module.server.google_compute_instance.this`, `terraform output`,
`terraform plan -replace=module.agent[\"k3s-agent-1\"].google_compute_instance.this` (look, do not apply).

## Say it in the interview

"I refactored copy-pasted VM resources into a module and used moved blocks, so the plan showed zero changes and no VM was recreated.
I also imported a firewall rule that existed outside Terraform with an import block and generated config, and I can read drift in a plan."
