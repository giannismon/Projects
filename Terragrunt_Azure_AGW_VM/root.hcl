# Root config. Every unit under envs/ includes this file with:
#   include "root" { path = find_in_parent_folders("root.hcl") }

locals {
  # env.hcl of the environment the unit lives in (envs/qa or envs/prod).
  # The search starts from the unit's folder, not from this file.
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

# Remote state for every unit, written into each unit as backend.tf.
# Each environment has its own storage account (state_storage_account in
# env.hcl, created once with the script in README > Before you start), accessed with your
# Entra ID login (no access keys). One key per unit, e.g.
#   envs/qa/vms -> account sttfmonastiridisqa, container tfstate,
#                  key terragrunt-agw-vm/envs/qa/vms/terraform.tfstate
remote_state {
  backend = "azurerm"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    resource_group_name  = "rg-tfstate"
    storage_account_name = local.env.state_storage_account
    container_name       = "tfstate"
    key                  = "terragrunt-agw-vm/${path_relative_to_include()}/terraform.tfstate"
    use_azuread_auth     = true
  }
}

# Written into every unit as provider.tf, so no module configures a provider.
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "azurerm" {
      features {
        key_vault {
          purge_soft_delete_on_destroy = true
        }
      }
    }
  EOF
}

# Inputs every unit gets. A module simply ignores an input it does not declare.
inputs = {
  resource_group_name = local.env.rg_name
  location            = local.env.location
  tags                = local.env.tags
}
