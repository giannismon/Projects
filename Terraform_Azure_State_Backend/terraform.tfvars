resource_group_name = "rg-tfstate"
location            = "West Europe"

# Production: the Object ID of the Entra group that may read/write the state.
# Not set: whoever runs terraform gets access (lab).
# admin_group_object_id = "00000000-0000-0000-0000-000000000000"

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
