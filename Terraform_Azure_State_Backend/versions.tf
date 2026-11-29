terraform {
  required_version = ">= 1.3"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.9"
    }
  }

  # No backend: this folder creates the state storage, so its own state stays local.
}

provider "azurerm" {
  features {}

  storage_use_azuread = true # the accounts have no access keys
}

provider "azuread" {} # Entra ID: creates the admin group, uses your az login

