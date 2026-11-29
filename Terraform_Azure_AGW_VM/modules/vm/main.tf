data "azurerm_client_config" "current" {}

locals {
  # Who may log in to the VMs with Microsoft Entra ID: the groups in
  # var.entra_logins, plus the deployer only if grant_deployer_login (lab).
  # The deployer is added here because its object_id comes from a data source
  # (same pattern as the deployer access policy in the keyvault module).
  deployer_login = var.grant_deployer_login ? {
    deployer = {
      object_id = data.azurerm_client_config.current.object_id
      admin     = true
    }
  } : {}

  entra_logins = merge(local.deployer_login, var.entra_logins)

  # Built from strings, not read with a data source, so it also works on the
  # very first apply when the resource group does not exist yet at plan time.
  resource_group_id = "/subscriptions/${data.azurerm_client_config.current.subscription_id}/resourceGroups/${var.resource_group_name}"
}

resource "azurerm_network_interface" "nic" {
  for_each = var.vms

  name                = "nic-monastiridis-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = each.value.private_ip == null ? "Dynamic" : "Static"
    private_ip_address            = each.value.private_ip
  }
}

resource "azurerm_linux_virtual_machine" "vm" {
  for_each = var.vms

  name                = "vm-monastiridis-${each.key}"
  resource_group_name = var.resource_group_name
  location            = var.location
  size                = each.value.vm_size
  zone                = each.value.zone
  admin_username      = var.admin_username
  tags                = var.tags

  # No passwords at all. People log in with Entra ID (extension + role below).
  # The SSH key is only the break-glass way in, for when Entra login is broken.
  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.admin_ssh_public_key
  }

  # The AADSSHLoginForLinux extension requires a system-assigned identity.
  identity {
    type = "SystemAssigned"
  }

  network_interface_ids = [azurerm_network_interface.nic[each.key].id]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = each.value.os_disk_type
  }

  source_image_reference {
    publisher = each.value.image.publisher
    offer     = each.value.image.offer
    sku       = each.value.image.sku
    version   = each.value.image.version
  }
}

# Installs the Entra ID login agent inside every VM. The Azure VM agent
# downloads it, so the VM needs outbound HTTPS to packages.microsoft.com,
# login.microsoftonline.com and pas.windows.net.
resource "azurerm_virtual_machine_extension" "entra_login" {
  for_each = azurerm_linux_virtual_machine.vm

  name                       = "AADSSHLoginForLinux"
  virtual_machine_id         = each.value.id
  publisher                  = "Microsoft.Azure.ActiveDirectory"
  type                       = "AADSSHLoginForLinux"
  type_handler_version       = "1.0"
  auto_upgrade_minor_version = true
  tags                       = var.tags
}

# Who may log in. Scope = the resource group, so one assignment covers every
# VM of the environment, including VMs added later to var.vms.
resource "azurerm_role_assignment" "entra_login" {
  for_each = local.entra_logins

  scope                = local.resource_group_id
  role_definition_name = each.value.admin ? "Virtual Machine Administrator Login" : "Virtual Machine User Login"
  principal_id         = each.value.object_id
}
