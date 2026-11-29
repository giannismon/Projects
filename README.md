# Projects

A collection of DevOps and automation scripts.

| Project | Description |
|---|---|
| [Trigger Azure Pipeline from VM](./Trigger_Azure_Pipeline_from_VM) | Monitors a URL every minute and auto-triggers an Azure DevOps pipeline to restart a service on failure, with a 2-hour cooldown |
| [Terraform Azure AGW + VM](./Terraform_Azure_AGW_VM) | Deploys Azure infrastructure (Application Gateway, VM, Bastion, Key Vault) with Terraform modules for QA and PROD environments |
| [Terragrunt Azure AGW + VM](./Terragrunt_Azure_AGW_VM) | Deploys Azure infrastructure (Application Gateway, VM, Bastion, Key Vault) with Terragrunt DRY configs for QA and PROD environments |
| [Terraform Azure State Backend](./Terraform_Azure_State_Backend) | Bootstrap: one locked-down Storage Account per environment (Entra ID only, versioning, soft delete, lock) plus the admin group with access, that hold the remote state of both AGW + VM projects. Apply it once, first |
