# Terraform Azure State Backend

Creates, **once**, the Azure Storage account where every other project in this repo keeps its Terraform state. This is the *bootstrap* step: Terraform needs a storage account for its state, but something has to create that storage account first.

## What it creates

| Resource | Setting | Why |
|---|---|---|
| Resource group `rg-tfstate` | `CanNotDelete` lock | nobody deletes it by accident, not even from the portal |
| Storage account `sttfstatemonastiridis` | `shared_access_key_enabled = false` | no access keys exist, so none can leak; access only with Entra ID |
| | blob versioning, 30-day soft delete | every state write keeps the previous version; a deleted state can be restored |
| | `GRS`, TLS 1.2, no public blobs, `prevent_destroy` | durable and locked down |
| Containers `tfstate-qa`, `tfstate-prod` | private | one per environment, so prod access can be granted separately |
| Role `Storage Blob Data Contributor` | for whoever runs this | needed to read/write state blobs; Owner alone is not enough |

## Who uses it

```
sttfstatemonastiridis
├── tfstate-qa
│   ├── terraform-agw-vm.tfstate                           ← Terraform_Azure_AGW_VM/envs/qa
│   └── terragrunt-agw-vm/envs/qa/<unit>/terraform.tfstate  ← one per Terragrunt unit
└── tfstate-prod
    ├── terraform-agw-vm.tfstate
    └── terragrunt-agw-vm/envs/prod/<unit>/terraform.tfstate
```

## Run it (once)

Requires the Azure CLI and **Owner** (or User Access Administrator) on the subscription, for the role assignment and the lock.

```bash
az login
cd Terraform_Azure_State_Backend
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

The apply waits 90 seconds after the role assignment: a new role takes a minute or two to apply, and the containers would fail with 403 without the wait.

The storage account name must be globally unique. If it is taken, set `storage_account_name` and change the same name in the backend blocks of the other projects.

## Its own state

This folder keeps its state **locally** (`terraform.tfstate`, ignored by git), because it cannot use a storage account that does not exist yet. It holds only a few resources; if it is ever lost, `terraform import` brings them back. To store it remotely too, add a `backend "azurerm"` block pointing at `tfstate-prod` and run `terraform init -migrate-state`.

## Next step for a real production setup

Put prod state in its **own** storage account (ideally in the prod subscription), so that access to prod state is fully separate from qa.
