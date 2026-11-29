# Terraform Azure State Backend

Creates, **once**, the Azure Storage where every other project in this repo keeps its Terraform state. This is the *bootstrap* step: Terraform needs a storage account for its state, but something has to create that storage account first.

## What it creates

One locked-down storage account **per environment**, all values in `terraform.tfvars`:

```
rg-tfstate                       ← CanNotDelete lock
├── sttfmonastiridisqa           ← LRS, 7-day retention
│   └── tfstate                  ← private container
└── sttfmonastiridisprod         ← GRS, 30-day retention
    └── tfstate
```

| Setting | Why |
|---|---|
| `shared_access_key_enabled = false` | no access keys exist, so none can leak; access only with Entra ID |
| blob versioning, soft delete (`retention_days`) | every state write keeps the previous version; a deleted state can be restored |
| `replication_type` per environment | prod can afford GRS (copy in a second region); qa does not need it |
| TLS 1.2, no public blobs, `prevent_destroy` | locked down; Terraform refuses to delete an account |
| one account per environment | prod state access is separate from qa: different roles, different account |

## Who gets access

Access is **Storage Blob Data Contributor** (read/write) or **Reader**. Owner or Contributor alone cannot read state blobs.

| Variable | Gets access to | Production |
|---|---|---|
| `admin_groups` | **every** environment | ✅ the platform team's group (`sg-tfstate-admins`) |
| `environments.<env>.access` | **that** environment only | ✅ its pipeline service principal, a read-only auditors group |
| `grant_deployer_access = true` | every environment, for whoever runs Terraform | ❌ lab shortcut only |

`for` + `merge` turn this into one role assignment per (environment, identity): `qa/tfstate-admins`, `prod/pipeline-prod`, `prod/auditors`, ...

A precondition refuses to plan if nobody would be able to write the state, and every Object ID must be a real GUID, so a forgotten placeholder fails at plan time, not halfway through an apply.

## Run it (once)

Requires the Azure CLI and **Owner** (or User Access Administrator) on the subscription, for the role assignments and the lock. As committed, `terraform.tfvars` is in **lab mode** (`grant_deployer_access = true`), so it works without any group.

```bash
az login
cd Terraform_Azure_State_Backend
terraform init
terraform plan -out=tfplan
terraform apply tfplan
terraform output backends      # what goes into each backend "azurerm" block
```

The apply waits 90 seconds after the role assignments: a new role takes a minute or two to apply, and the containers would fail with 403 without the wait.

Storage account names must be globally unique. If one is taken, change it here and in the backend of that environment (`envs/<env>/main.tf` in the Terraform project, `state_storage_account` in `env.hcl` for Terragrunt).

## Its own state

This folder keeps its state **locally** (`terraform.tfstate`, ignored by git), because it cannot use a storage account that does not exist yet. It holds only a few resources; if it is ever lost, `terraform import` brings them back. To store it remotely too, add a `backend "azurerm"` block pointing at the prod account and run `terraform init -migrate-state`.

## Going to production

1. Create `sg-tfstate-admins` (identity team), put its Object ID in `admin_groups`, and set `grant_deployer_access = false`. If you just joined the group, `az logout` and `az login` again so your token carries the new membership.
2. Give each environment's pipeline service principal access in `environments.<env>.access`, and only to its own environment.
3. Ideally each environment's storage account lives in that environment's own subscription.
