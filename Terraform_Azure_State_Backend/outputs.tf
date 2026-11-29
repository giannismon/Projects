output "backends" {
  description = "Per environment, exactly what goes into its backend \"azurerm\" block."
  value = {
    for env, sa in azurerm_storage_account.state : env => {
      resource_group_name  = azurerm_resource_group.state.name
      storage_account_name = sa.name
      container_name       = azurerm_storage_container.tfstate[env].name
    }
  }
}
