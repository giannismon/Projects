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

  # First apply: no backend, the state stays local (the storage does not exist yet).
  # Right after it, uncomment this block and run `terraform init -migrate-state`:
  # the state moves to Azure, so anyone else who runs this folder sees the same
  # state instead of trying to create everything again.
  #
  # backend "azurerm" {
  #   resource_group_name  = "rg-tfstate"
  #   storage_account_name = "sttfmonastiridisprod"
  #   container_name       = "tfstate"
  #   key                  = "bootstrap.tfstate"
  #   use_azuread_auth     = true
  # }
}

provider "azurerm" {
  features {}

  storage_use_azuread = true # the accounts have no access keys
}

provider "azuread" {} # Entra ID: creates the admin group, uses your az login

