################################## Resource Group ##################################
resource_group_name = "rg-tfstate"
location            = "West Europe"

################################## Access ##################################
# Production: access through Entra GROUPS, never through one person, and
# grant_deployer_access = false. The platform team's group gets read/write on
# the state of every environment.
# Object ID: Entra ID > Groups > the group > Object ID
#            (az ad group show --group sg-tfstate-admins --query id -o tsv)
admin_groups = {
  # tfstate-admins = {
  #   object_id = "00000000-0000-0000-0000-000000000000" # sg-tfstate-admins
  # }
}

# Lab: until the groups exist, whoever runs terraform gets read/write.
grant_deployer_access = true

################################## Environments ##################################
# One storage account per environment. Add an environment = add an entry.
# access: extra identities for that environment only (its pipeline, auditors).
environments = {
  qa = {
    storage_account_name = "sttfmonastiridisqa"
    replication_type     = "LRS" # qa can be rebuilt: one region is enough
    retention_days       = 7
    # access = {
    #   pipeline-qa = {
    #     object_id = "00000000-0000-0000-0000-000000000000" # qa service connection
    #   }
    # }
  }
  prod = {
    storage_account_name = "sttfmonastiridisprod"
    replication_type     = "GRS" # copy in a second region
    retention_days       = 30
    # access = {
    #   pipeline-prod = {
    #     object_id = "00000000-0000-0000-0000-000000000000" # prod service connection
    #   }
    #   auditors = {
    #     object_id = "00000000-0000-0000-0000-000000000000" # sg-tfstate-auditors
    #     role      = "Storage Blob Data Reader"               # read only
    #   }
    # }
  }
}

################################## Tags ##################################
tags = {
  purpose    = "terraform-state"
  managed_by = "terraform"
}
