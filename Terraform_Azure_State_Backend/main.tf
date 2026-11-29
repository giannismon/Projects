# Creates, once, the storage where every other project keeps its Terraform
# state: one locked-down storage account per environment, each with a
# "tfstate" container. All values come from terraform.tfvars.

data "azurerm_client_config" "current" {}

locals {
  # The platform team's groups: read/write on every environment.
  admin_access = {
    for name, g in var.admin_groups : name => {
      object_id = g.object_id
      role      = "Storage Blob Data Contributor"
    }
  }

  # Lab shortcut only (grant_deployer_access = true): whoever runs this.
  deployer_access = var.grant_deployer_access ? {
    deployer = {
      object_id = data.azurerm_client_config.current.object_id
      role      = "Storage Blob Data Contributor"
    }
  } : {}

  # One entry per (environment, identity), e.g.
  #   "qa/tfstate-admins"  => { environment = "qa",   object_id = ..., role = ... }
  #   "prod/pipeline-prod" => { environment = "prod", object_id = ..., role = ... }
  state_access = merge([
    for env, cfg in var.environments : {
      for name, a in merge(local.admin_access, local.deployer_access, cfg.access) :
      "${env}/${name}" => {
        environment = env
        object_id   = a.object_id
        role        = a.role
      }
    }
  ]...)
}

resource "azurerm_resource_group" "state" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags

  lifecycle {
    # Without anyone with read/write, nobody could create the containers or
    # ever write a state file.
    precondition {
      condition     = length(var.admin_groups) > 0 || var.grant_deployer_access
      error_message = "Set admin_groups (production) or grant_deployer_access = true (lab): someone must be able to write the state."
    }
  }
}

resource "azurerm_storage_account" "state" {
  for_each = var.environments

  name                     = each.value.storage_account_name
  resource_group_name      = azurerm_resource_group.state.name
  location                 = azurerm_resource_group.state.location
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = each.value.replication_type
  tags                     = merge(var.tags, { environment = each.key })

  # Entra ID only: there are no access keys that could leak.
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true

  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false

  blob_properties {
    versioning_enabled = true # every state write keeps the previous version

    delete_retention_policy {
      days = each.value.retention_days # a deleted state file can be restored
    }

    container_delete_retention_policy {
      days = each.value.retention_days
    }
  }

  # Losing an account means losing the state of that environment.
  lifecycle {
    prevent_destroy = true
  }
}

# Read/write (or read-only) on the state blobs. Owner or Contributor are NOT
# enough: blob data needs a data role.
resource "azurerm_role_assignment" "state" {
  for_each = local.state_access

  scope                = azurerm_storage_account.state[each.value.environment].id
  role_definition_name = each.value.role
  principal_id         = each.value.object_id
}

# A new role assignment takes a minute or two to apply. Without this wait the
# containers below fail with 403 on the very first apply.
resource "time_sleep" "rbac_propagation" {
  create_duration = "90s"

  depends_on = [azurerm_role_assignment.state]
}

resource "azurerm_storage_container" "tfstate" {
  for_each = azurerm_storage_account.state

  name                  = "tfstate"
  storage_account_name  = each.value.name
  container_access_type = "private"

  depends_on = [time_sleep.rbac_propagation]
}

# Second safety net: nobody can delete the resource group or the accounts from
# the portal or the CLI either, until the lock is removed on purpose.
resource "azurerm_management_lock" "state" {
  name       = "do-not-delete-tfstate"
  scope      = azurerm_resource_group.state.id
  lock_level = "CanNotDelete"
  notes      = "Holds the Terraform and Terragrunt state of every environment."

  depends_on = [azurerm_storage_container.tfstate]
}
