# Creates, once, the storage for the Terraform state of every environment:
# one locked-down storage account per environment, each with a "tfstate" container.

data "azurerm_client_config" "current" {}

locals {
  # Who may read/write the state: the admin group (production) or,
  # until that group exists, whoever runs terraform (lab).
  state_admin = coalesce(var.admin_group_object_id, data.azurerm_client_config.current.object_id)
}

resource "azurerm_resource_group" "state" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

resource "azurerm_storage_account" "state" {
  for_each = var.environments

  name                     = each.value.storage_account_name
  resource_group_name      = azurerm_resource_group.state.name
  location                 = azurerm_resource_group.state.location
  account_tier             = "Standard"
  account_replication_type = each.value.replication_type
  tags                     = var.tags

  shared_access_key_enabled       = false # no access keys: Entra ID only
  allow_nested_items_to_be_public = false # nothing public
  min_tls_version                 = "TLS1_2"

  blob_properties {
    versioning_enabled = true # keeps every previous version of a state file

    delete_retention_policy {
      days = each.value.retention_days # a deleted state file can be restored
    }
  }

  lifecycle {
    prevent_destroy = true # terraform refuses to delete it
  }
}

# Read/write on the state files. Owner alone is not enough for blob data.
resource "azurerm_role_assignment" "state" {
  for_each = azurerm_storage_account.state

  scope                = each.value.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.state_admin
}

# A new role needs a minute or two before it works.
resource "time_sleep" "wait_for_role" {
  create_duration = "90s"
  depends_on      = [azurerm_role_assignment.state]
}

resource "azurerm_storage_container" "tfstate" {
  for_each = azurerm_storage_account.state

  name                 = "tfstate"
  storage_account_name = each.value.name

  depends_on = [time_sleep.wait_for_role]
}

# Nobody can delete the resource group, not even from the portal.
resource "azurerm_management_lock" "state" {
  name       = "do-not-delete"
  scope      = azurerm_resource_group.state.id
  lock_level = "CanNotDelete"

  depends_on = [azurerm_storage_container.tfstate]
}
