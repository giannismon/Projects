# Creates, once, the storage for the Terraform state of every environment:
# one locked-down storage account per environment, each with a "tfstate"
# container, and the admin group whose members may read/write it.

data "azuread_client_config" "current" {} # who runs terraform

# The admin group. First apply: created. Later applies: already in the state,
# nothing to do. If a group with this name was made by hand, the apply stops
# instead of creating a duplicate (import it once, see README).
resource "azuread_group" "state_admins" {
  display_name            = var.admin_group_name
  security_enabled        = true
  prevent_duplicate_names = true
  owners                  = [data.azuread_client_config.current.object_id]

  # Whoever creates the group becomes its owner. Later applies, by anyone,
  # leave the owners alone (manage them in the portal).
  lifecycle {
    ignore_changes = [owners]
  }
}

# Whoever creates the group becomes a member. Later applies, by anyone, keep
# that membership as it is, and members added in the portal are never removed.
resource "azuread_group_member" "first_admin" {
  group_object_id  = azuread_group.state_admins.object_id
  member_object_id = data.azuread_client_config.current.object_id

  lifecycle {
    ignore_changes = [member_object_id]
  }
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

# Read/write on the state files, for the GROUP (not for one person).
# Owner alone is not enough for blob data.
#
# One role on the whole resource group: every storage account in it inherits
# it, including the account of an environment added later, which therefore
# works at once with no new role and no wait.
resource "azurerm_role_assignment" "state" {
  scope                = azurerm_resource_group.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azuread_group.state_admins.object_id
}

# First apply only: the new role and the new group membership need a minute
# or two before they work.
resource "time_sleep" "wait_for_role" {
  create_duration = "90s"
  depends_on      = [azurerm_role_assignment.state, azuread_group_member.first_admin]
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
