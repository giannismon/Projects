output "id" {
  description = "Resource id of the identity, what the Application Gateway needs."
  value       = azurerm_user_assigned_identity.identity.id
}

output "principal_id" {
  description = "Object id of the identity, what the Key Vault access policy needs."
  value       = azurerm_user_assigned_identity.identity.principal_id
}
