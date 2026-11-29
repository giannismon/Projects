output "resource_group_name" {
  description = "Goes into resource_group_name of every backend block."
  value       = azurerm_resource_group.state.name
}

output "storage_account_name" {
  description = "Goes into storage_account_name of every backend block."
  value       = azurerm_storage_account.state.name
}

output "containers" {
  description = "Container per environment, for container_name of the backend blocks."
  value       = [for c in azurerm_storage_container.state : c.name]
}
