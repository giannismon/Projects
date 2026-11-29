# In the Terraform project this identity is a resource in envs/<env>/main.tf.
# Terragrunt units can only call modules, so here it is a module of its own.
resource "azurerm_user_assigned_identity" "identity" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}
