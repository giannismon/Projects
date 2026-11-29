terraform {
  required_version = ">= 1.3" # optional() with a default value in an object type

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

  # No backend block on purpose: this folder creates the storage that every
  # other project uses for its state, so its own state stays LOCAL.
}

provider "azurerm" {
  features {}

  # Containers are created through Entra ID, because the accounts have no access keys.
  storage_use_azuread = true
}
