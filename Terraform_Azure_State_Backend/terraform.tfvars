resource_group_name = "rg-tfstate"
location            = "West Europe"

# Created by terraform, with you as a member. Add colleagues to it in the portal.
admin_group_name = "sg-tfstate-admins"

environments = {
  qa = {
    storage_account_name = "sttfmonastiridisqa"
    replication_type     = "LRS"
    retention_days       = 7
  }
  prod = {
    storage_account_name = "sttfmonastiridisprod"
    replication_type     = "GRS"
    retention_days       = 30
  }
}

tags = {
  purpose    = "terraform-state"
  managed_by = "terraform"
}
