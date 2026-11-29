# Terraform Azure State Backend

Creates, **once**, the storage where the Terraform and Terragrunt projects keep their state. Run it first: the other projects need this storage to exist.

## What it creates

```
rg-tfstate                       ← "do not delete" lock
├── sttfmonastiridisqa           ← LRS, deleted state restorable for 7 days
│   └── tfstate                  ← container
└── sttfmonastiridisprod         ← GRS, deleted state restorable for 30 days
    └── tfstate
```

Every storage account:
- has **no access keys**: access only with Entra ID
- keeps **every previous version** of each state file
- cannot be deleted by Terraform (`prevent_destroy`) or from the portal (lock)

All values are in `terraform.tfvars`. Another environment = another entry in `environments`.

## Who can read/write the state

| `admin_group_object_id` in tfvars | Who gets access |
|---|---|
| not set (as committed, **lab**) | whoever runs `terraform apply` |
| the Object ID of an Entra group (**production**) | the members of that group |

## Run it

Requires the Azure CLI and **Owner** on the subscription.

```bash
az login
terraform init
terraform plan -out=tfplan
terraform apply tfplan
terraform output storage_accounts
```

The apply pauses for 90 seconds: a new role needs a minute or two before it works.

## Good to know

- Storage account names are **globally unique**. If one is taken, change it here and in that environment's backend (`envs/<env>/main.tf` for Terraform, `state_storage_account` in `env.hcl` for Terragrunt).
- This folder keeps its **own** state locally (`terraform.tfstate`, not in git), because it creates the storage the others use.
