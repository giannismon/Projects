# Terragrunt Azure AGW + VM

The same infrastructure as [Terraform_Azure_AGW_VM](../Terraform_Azure_AGW_VM), built with Terragrunt: an Application Gateway (WAF_v2) with an HTTP → HTTPS redirect, a self-signed certificate in Key Vault, Linux VMs with data disks, and Azure Bastion, for **QA** and **PROD**.

The modules are exact copies of the Terraform ones. The only addition is `identity`, because Terragrunt units can only call modules. VMs and disks are maps, so you add a VM by adding data. You never add a unit or a module for it.

## Layout

```
Terragrunt_Azure_AGW_VM/
├── root.hcl                  # provider + inputs every unit gets (rg name, location, tags)
├── envs/
│   ├── qa/
│   │   ├── env.hcl           # ALL qa values: the equivalent of terraform.tfvars
│   │   ├── rg/               # one folder = one unit = one state
│   │   ├── identity/
│   │   ├── keyvault/
│   │   ├── networking/
│   │   ├── vms/
│   │   ├── disks/
│   │   ├── agw/
│   │   └── bastion/
│   └── prod/                 # same units, only env.hcl differs
├── pipelines/                # Azure DevOps pipeline (see Pipeline below)
└── modules/                  # rg, identity, keyvault, networking, vm, disk, agw, bastion
```

| Terraform project | Terragrunt project |
|---|---|
| `envs/qa/terraform.tfvars` | `envs/qa/env.hcl` |
| `module "vms" { ... }` in `main.tf` | `envs/qa/vms/terragrunt.hcl` |
| `module.networking.subnet_ids["vm"]` | `dependency.networking.outputs.subnet_ids["vm"]` |
| one state for the whole env | one state per unit |

## Dependency order

```
rg
├── identity ── keyvault
└── networking
     ├── vms ── disks
     ├── bastion
     └── agw   (also needs identity, keyvault and vms)
```

Terragrunt works out this order from the `dependency` / `dependencies` blocks.

## Add a second VM

In `envs/qa/env.hcl` add an entry under `vms`, and its disks under `disks` if it needs any:

```hcl
vms = {
  qa   = { ... }                                              # existing
  app2 = { private_ip = "10.0.1.11", vm_size = "Standard_B1s" } # new
}

disks = {
  disk1 = { ... }                                    # existing
  disk2 = { ... }                                    # existing
  disk3 = { vm = "app2", disk_size_gb = 256, lun = 0 } # new
}
```

`vms` creates `vm-monastiridis-app2`, `disks` attaches `disk3` to it, and `agw` adds its IP to the backend pool. All three unit files stay as they are.

The map key (`qa`, `app2`, `disk1`) is the resource's identity in state. Renaming a key destroys the resource and creates it again, so a disk loses its data.

## VM login: Microsoft Entra ID, no passwords

No VM has a password, and none is passed around:

- Every VM gets a system-assigned identity and the `AADSSHLoginForLinux` extension (the Entra login agent).
- Login rights are Azure roles on the resource group: `Virtual Machine Administrator Login` (sudo) or `Virtual Machine User Login`. Teams go in `entra_logins` in `env.hcl` as Entra groups; `grant_deployer_login = true` (lab only, as committed) also lets whoever runs terragrunt log in.
- The local admin has only an SSH public key (`~/.ssh/id_rsa.pub`), as break-glass.

Connect: Azure portal → the VM → **Connect → Bastion** → Authentication type **Microsoft Entra ID**.

## State: remote, one file per unit

`root.hcl` has a single `remote_state` block that every unit inherits. Terragrunt writes it into each unit as `backend.tf`:

| Unit | Storage account (`state_storage_account` in `env.hcl`) | Container | Key |
|---|---|---|---|
| `envs/qa/vms` | `sttfmonastiridisqa` | `tfstate` | `terragrunt-agw-vm/envs/qa/vms/terraform.tfstate` |
| `envs/prod/agw` | `sttfmonastiridisprod` | `tfstate` | `terragrunt-agw-vm/envs/prod/agw/terraform.tfstate` |

Each environment has its own storage account, created once with the script in **Before you start**, with no access keys, accessed with your Entra ID login (`use_azuread_auth`). Every unit has its own state **and its own lock**, so two people can apply different units at the same time.

The folder path is part of the key: renaming `envs/` or a unit folder after the first deploy points Terragrunt at a new, empty state. Move the state first.

## Before you start: create the state storage (once)

The state is stored remotely, in Azure Storage: one storage account per environment (`sttfmonastiridisqa`, `sttfmonastiridisprod`), each with a `tfstate` container. Access goes to the group `sg-tfstate-admins`, not to a person. Terraform and Terragrunt only **use** this storage, they do not create it, so run this **once, before the first `apply`** (Git Bash; needs the Azure CLI, `az login`, **Owner** on the subscription and the right to create groups in Entra ID).

**Part 1: storage, group, role**

```bash
RG="rg-tfstate"
LOCATION="westeurope"
GROUP="sg-tfstate-admins"
ME="$(az ad signed-in-user show --query id -o tsv)"

# 1. The resource group
az group create --name "$RG" --location "$LOCATION"

# 2. One storage account per environment: no access keys, nothing public, TLS 1.2
az storage account create --name sttfmonastiridisqa --resource-group "$RG" --location "$LOCATION" \
  --sku Standard_LRS --min-tls-version TLS1_2 --allow-blob-public-access false --allow-shared-key-access false
az storage account create --name sttfmonastiridisprod --resource-group "$RG" --location "$LOCATION" \
  --sku Standard_GRS --min-tls-version TLS1_2 --allow-blob-public-access false --allow-shared-key-access false

# 3. Keep every version of a state file; a deleted one can be restored (qa 7 days, prod 30)
az storage account blob-service-properties update --account-name sttfmonastiridisqa --resource-group "$RG" \
  --enable-versioning true --enable-delete-retention true --delete-retention-days 7
az storage account blob-service-properties update --account-name sttfmonastiridisprod --resource-group "$RG" \
  --enable-versioning true --enable-delete-retention true --delete-retention-days 30

# 4. The admin group, only if it does not exist yet (Entra ID would happily create a second one)
GROUP_ID="$(az ad group show --group "$GROUP" --query id -o tsv 2>/dev/null)"
if [ -z "$GROUP_ID" ]; then
  GROUP_ID="$(az ad group create --display-name "$GROUP" --mail-nickname "$GROUP" --query id -o tsv)"
fi

# 5. You, as a member of the group
if [ "$(az ad group member check --group "$GROUP_ID" --member-id "$ME" --query value -o tsv)" != "true" ]; then
  az ad group member add --group "$GROUP_ID" --member-id "$ME"
fi

# 6. Read/write on the state, for the GROUP, on the whole resource group (every account inherits it)
az role assignment create --assignee-object-id "$GROUP_ID" --assignee-principal-type Group \
  --role "Storage Blob Data Contributor" --scope "$(az group show --name "$RG" --query id -o tsv)"
```

**Sign in again**, so your token knows you are now in the group (without this, Part 2 fails with `403`):

```bash
az logout && az login
```

**Part 2: containers and lock**

```bash
RG="rg-tfstate"

# 7. The "tfstate" container in each account
az storage container create --name tfstate --account-name sttfmonastiridisqa --auth-mode login
az storage container create --name tfstate --account-name sttfmonastiridisprod --auth-mode login

# 8. Nobody can delete it by accident
az lock create --name do-not-delete --resource-group "$RG" --lock-type CanNotDelete
```

If step 7 still fails with `403`, the new role is not active yet: wait a minute and run it again. To give a colleague access later, add them to `sg-tfstate-admins` (portal, or `az ad group member add`); nothing else changes.

## Run it

Requires:
- Terraform, Terragrunt (`choco install terragrunt`) and the Azure CLI
- the state storage created once (**Before you start**)
- `az login` with **Owner** or **User Access Administrator** (the VM login role assignments need it)
- an SSH key at `~/.ssh/id_rsa.pub` (`ssh-keygen -t rsa -b 4096`)

```bash
cd envs/qa
terragrunt hcl validate          # checks the HCL of every unit
terragrunt run --all apply       # every unit, in dependency order
terragrunt run --all plan        # once everything exists
```

One unit on its own:

```bash
cd envs/qa/vms
terragrunt plan
terragrunt apply
```

## Pipeline (Azure DevOps)

`pipelines/azure-pipelines.yml`, with three small templates next to it:

```
pull request to master:  validate
push to master:          validate ──► qa: plan ──► apply ──► prod: plan ──► (approval) ──► apply
```

| Stage | What it runs |
|---|---|
| validate | `terragrunt hcl fmt --check`, `terraform fmt -check`, `terraform validate` on every module (no Azure access) |
| qa / prod | `terragrunt run --all plan`, then `terragrunt run --all apply` in a deployment job of the Azure DevOps environment `qa` / `prod` |

It runs on a Microsoft-hosted agent (`ubuntu-latest`), installs pinned Terraform and Terragrunt and checks their checksums, and signs in to Azure with a service connection per environment (workload identity federation, no secret). Terraform and the backend use that sign-in through the `AzureCLI@2` task.

### Set it up once

1. **Service connections** (Project settings → Service connections → New → Azure Resource Manager → Workload identity federation, automatic): `azure-qa` and `azure-prod`, scoped to the subscription. Each gets its own service principal, with Contributor.
2. **Extra rights for each service principal** (its Object ID is on the service connection → Manage service principal):
   ```bash
   SP="<object id of the service principal>"
   # the vms unit creates the VM login role assignments, which Contributor cannot do
   az role assignment create --assignee-object-id "$SP" --assignee-principal-type ServicePrincipal \
     --role "User Access Administrator" --scope "/subscriptions/$(az account show --query id -o tsv)"
   # read/write on the state
   az ad group member add --group sg-tfstate-admins --member-id "$SP"
   ```
3. **Environments** (Pipelines → Environments): `qa` and `prod`. On `prod`: Approvals and checks → Approvals.
4. **Pipeline variable** `adminSshPublicKey`: the contents of `~/.ssh/id_rsa.pub` (a public key, not a secret).
5. **The pipeline** (Pipelines → New pipeline → GitHub → this repo → Existing Azure Pipelines YAML file): `/Terragrunt_Azure_AGW_VM/pipelines/azure-pipelines.yml`.
6. **First run**: Run pipeline and tick **First deploy**. Plan needs the environments to exist, so the first run goes straight to apply. Every later run plans first.

### Good to know

- The apply job plans again before applying. Read the plan job's log before approving prod.
- With `grant_deployer_login = true` in `env.hcl`, the pipeline's service principal becomes a VM admin. In production set it to `false` and use groups in `entra_logins`.
- `sg-tfstate-admins` gives both service principals access to both environments' state. For strict separation, give each one `Storage Blob Data Contributor` on its own environment's storage account instead.
- `User Access Administrator` can grant any role. In production, prefer *Role Based Access Control Administrator* with a condition that only allows the two VM login roles.
- A Microsoft-hosted agent works because the state storage has a public endpoint, protected by Entra ID. If you make it private, move to a self-hosted agent inside the VNet.

## Things to know

- **`run --all` runs everything below the current folder.** From `envs/` it would hit qa **and** prod. Always run it from inside `envs/qa` or `envs/prod`.
- **`run --all plan` on a fresh environment fails.** The units have no `mock_outputs`, so `plan` needs its dependencies to exist already. Use `run --all apply` for the first deploy.
- **`.terragrunt-cache` is disposable.** State is remote, so deleting the cache only means the next run downloads providers and modules again. Add `--provider-cache` to `run --all` to download the provider once for all units; do not use `TF_PLUGIN_CACHE_DIR` with `run --all`, the units run in parallel and clash on it.

## Going to production

The design is already production's; only the lab shortcut changes:

1. **Groups** (owned by the identity team): `sg-vm-admins-<env>` (sudo) and optionally `sg-vm-users-<env>`.
2. In each `env.hcl`: uncomment `entra_logins`, put the groups' Object IDs (`az ad group show --group sg-vm-admins-prod --query id -o tsv`) and set `grant_deployer_login = false`.
3. **Run from a pipeline**, one service connection per environment (workload identity federation, no secret), with an approval gate on prod. Nobody applies prod from a laptop.
4. People get admin access just-in-time: PIM for Groups on `sg-vm-admins-prod`.
