# Terraform Azure State Backend

Creates, **once**, the storage where the Terraform and Terragrunt projects keep their state, and the admin group that may use it. Run it first: the other projects need this storage to exist.

## What it creates

```
Entra ID
└── sg-tfstate-admins            ← admin group: you are owner and member

rg-tfstate                       ← "do not delete" lock
├── sttfmonastiridisqa           ← LRS, deleted state restorable for 7 days
│   └── tfstate                  ← container
└── sttfmonastiridisprod         ← GRS, deleted state restorable for 30 days
    └── tfstate
```

- Every storage account has **no access keys** (Entra ID only), keeps **every previous version** of each state file, and cannot be deleted by Terraform (`prevent_destroy`) or from the portal (lock).
- **Read/write on the state goes to the group**, not to a person, as **one role on the whole `rg-tfstate`**. Every storage account in it inherits that role. You get access because you are a member. To give a colleague access, add them to `sg-tfstate-admins` in the portal: nothing to change in code.

All values are in `terraform.tfvars`. Another environment = another entry in `environments`: the plan only adds its storage account and container, and it works at once because it inherits the existing role (no new role, no wait).

## Run it

Requires the Azure CLI, **Owner** on the subscription, and the right to create groups in Entra ID.

```bash
az login
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

The apply pauses for 90 seconds: a new role and a new group membership need a minute or two before they work. Then sign in again, so your token carries the new group, before using the other projects:

```bash
az logout && az login
```

If the containers fail with `403` on the very first apply, your token was issued before you joined the group: run `az logout && az login` and `terraform apply` again.

## Good to know

- **Does the group already exist?** Terraform knows from its state: the first apply creates it, later applies leave it alone. If someone created a group with the same name by hand, the apply stops instead of making a duplicate. Bring it under Terraform once with `terraform import azuread_group.state_admins /groups/<object id>`.
- Storage account names are **globally unique**. If one is taken, change it here and in that environment's backend (`envs/<env>/main.tf` for Terraform, `state_storage_account` in `env.hcl` for Terragrunt).
- This folder keeps its **own** state locally (`terraform.tfstate`, not in git), because it creates the storage the others use.
