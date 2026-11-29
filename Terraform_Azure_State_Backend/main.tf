# Creates the place where every other project keeps its Terraform state.
# Run once, before any environment. This folder itself uses LOCAL state on
# purpose: it cannot store its state in a storage account it has not created yet.

terraform {
  required_version = ">= 1.3"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.9"
    }
  }
}

provider "azurerm" {
  features {}

  # Containers are created through Entra ID, because the account has no access keys.
  storage_use_azuread = true
}

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "state" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

resource "azurerm_storage_account" "state" {
  name                     = var.storage_account_name
  resource_group_name      = azurerm_resource_group.state.name
  location                 = azurerm_resource_group.state.location
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = "GRS" # a copy in a second region
  tags                     = var.tags

  # Entra ID only: there are no access keys that could leak.
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true

  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false

  blob_properties {
    versioning_enabled = true # every state write keeps the previous version

    delete_retention_policy {
      days = 30 # a deleted state file can be restored for 30 days
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  # Losing this account means losing the state of every environment.
  lifecycle {
    prevent_destroy = true
  }
}

# Whoever runs this gets read/write on the state blobs. Owner or Contributor
# are NOT enough: blob data needs a data role.
resource "azurerm_role_assignment" "deployer" {
  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

# A new role assignment takes a minute or two to apply. Without this wait the
# containers below fail with 403 on the very first apply.
resource "time_sleep" "rbac_propagation" {
  create_duration = "90s"

  depends_on = [azurerm_role_assignment.deployer]
}

# One container per environment (tfstate-qa, tfstate-prod), so access to prod
# state can later be granted separately from qa (role assignment on the container).
# Container names need 3-63 characters, hence the prefix.
resource "azurerm_storage_container" "state" {
  for_each = toset(var.environments)

  name                  = "tfstate-${each.key}"
  storage_account_name  = azurerm_storage_account.state.name
  container_access_type = "private"

  depends_on = [time_sleep.rbac_propagation]
}

# Second safety net: nobody can delete the resource group or the account from
# the portal or the CLI either, until the lock is removed on purpose.
resource "azurerm_management_lock" "state" {
  name       = "do-not-delete-tfstate"
  scope      = azurerm_resource_group.state.id
  lock_level = "CanNotDelete"
  notes      = "Holds the Terraform and Terragrunt state of every environment."

  depends_on = [azurerm_storage_container.state]
}
