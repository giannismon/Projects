output "storage_accounts" {
  description = "Storage account of each environment, for its backend block (container: tfstate)."
  value       = { for env, sa in azurerm_storage_account.state : env => sa.name }
}

output "admin_group" {
  description = "The group whose members may read/write the state."
  value = {
    name      = azuread_group.state_admins.display_name
    object_id = azuread_group.state_admins.object_id
  }
}
