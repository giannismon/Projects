output "storage_accounts" {
  description = "Storage account of each environment, for its backend block (container: tfstate)."
  value       = { for env, sa in azurerm_storage_account.state : env => sa.name }
}
