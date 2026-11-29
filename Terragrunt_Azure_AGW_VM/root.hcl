# Root config. Every unit under live/ includes this file with:
#   include "root" { path = find_in_parent_folders("root.hcl") }

locals {
  # env.hcl of the environment the unit lives in (live/qa or live/prod).
  # The search starts from the unit's folder, not from this file.
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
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
