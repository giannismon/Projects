# Terraform Azure AGW + VM

Deploys a production-ready Azure infrastructure using Terraform modules, supporting both **QA** and **PROD** environments. The setup includes an Application Gateway (WAF_v2) as a reverse proxy in front of a Windows/Linux VM, with HTTP → HTTPS redirect using a self-signed certificate stored in Key Vault, secured with Azure Bastion for private access, and a WAF Policy for IP blocking and OWASP protection.

## Architecture

```
Terraform_Azure_AGW_VM/
├── envs/
│   ├── qa/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   ├── terraform.tfvars
│   │   └── outputs.tf
│   └── prod/
│       ├── main.tf
│       ├── variables.tf
│       ├── terraform.tfvars
│       └── outputs.tf
└── modules/
    ├── rg/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── keyvault/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── networking/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── vm/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── disk/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── agw/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    └── bastion/
        ├── main.tf
        ├── variables.tf
        └── outputs.tf
```

## Deployment Order

Terraform creates resources in this order based on dependencies:

1. **Resource Group** — everything else depends on it
2. **User Assigned Identity** — created in env main.tf, needed by Key Vault and AGW
3. **Key Vault** + **Networking** — parallel; Key Vault depends on the identity's principal_id
4. **Virtual Machine** — requires VM subnet (networking); then the Entra ID login extension and login roles
5. **Managed Disks (x2)** — parallel, attached to the VM after it is created
6. **Application Gateway (WAF_v2)** — requires AGW subnet, VM private IP, identity, and SSL cert from Key Vault
7. **Azure Bastion** — requires the Bastion subnet

## Infrastructure Components

| Module | Resource | Description |
|---|---|---|
| `rg` | Resource Group | Groups all resources per environment |
| *(env main.tf)* | User Assigned Identity | Grants AGW access to Key Vault certificates |
| `keyvault` | Key Vault + secrets & certificates (`for_each`) | Access policies, secrets and certificates come from maps |
| `networking` | VNet + Subnets (`for_each`) | Any number of subnets, keyed by logical name |
| `vm` | Virtual Machines (`for_each`) | Any number of VMs in the private subnet, no public IP, no password: login with Microsoft Entra ID |
| `disk` | Managed Disks (`for_each`) | Any number of data disks, each attached to a named VM |
| `agw` | Application Gateway WAF_v2 + WAF Policy | Public-facing reverse proxy with HTTPS termination, HTTP→HTTPS redirect, IP blocking, and OWASP 3.2 rules. Listeners, pools, rules, probes and WAF rules are all `dynamic` blocks driven by maps |
| `bastion` | Azure Bastion | Secure RDP/SSH access without public IP |

## Adding Resources

Every collection is a map keyed by a stable logical name, so adding infrastructure
means adding a map entry in `terraform.tfvars` — no `.tf` file is touched:

```hcl
vms = {
  app1 = {
    private_ip = "10.0.1.10"
    vm_size    = "Standard_B1s"
  }
  app2 = {
    private_ip = "10.0.1.11"
    vm_size    = "Standard_B2s"
  }
}

disks = {
  data = {
    vm           = "app1"
    disk_size_gb = 100
    lun          = 0
  }
  logs = {
    vm           = "app2"
    disk_size_gb = 50
    lun          = 0
  }
}
```

Maps are keyed on a logical name rather than indexed with `count`, so removing one
entry destroys only that resource instead of re-indexing everything after it. The key
is the identity in state: renaming a key means destroy and create.

`lun` is explicit per disk and must be unique **per VM** — deriving it from key order
would shift every other disk's `lun` when one is removed, re-attaching all of them.

Requires **Terraform >= 1.3** for optional object attributes with defaults.

Not every resource is a map: there is one resource group per environment (everything
hangs off it) and Azure allows only one Bastion host per VNet. Both modules take no
provider block, so the root can still call any of them with `for_each` if a second
one is ever needed.

## Security

### VM login with Microsoft Entra ID

No VM has a password. People log in with their own Entra ID account:

- Every VM gets a **system-assigned identity** and the **`AADSSHLoginForLinux`** extension, which installs the Entra login agent inside the VM.
- Who may log in is an Azure role on the resource group: **`Virtual Machine Administrator Login`** (sudo) or **`Virtual Machine User Login`**. Teams are Entra **groups** in `entra_logins`; `grant_deployer_login = true` (lab only) also lets whoever runs Terraform log in.
- Taking someone out of the group takes away their access. There is no shared password to leak, rotate or type.
- The local admin has only an SSH **public** key (`~/.ssh/id_rsa.pub`), kept as break-glass for when Entra login is broken.
- The VMs need outbound HTTPS to `packages.microsoft.com`, `login.microsoftonline.com` and `pas.windows.net`. Subnets created by azurerm 3.x keep Azure's default outbound access; on a private subnet add a NAT Gateway.

Connect: Azure portal → the VM → **Connect → Bastion** → Authentication type **Microsoft Entra ID**.

### HTTPS Termination

The AGW terminates HTTPS using a self-signed certificate generated and stored in Key Vault:

- A **User Assigned Identity** is attached to the AGW and granted `Get` permission on Key Vault certificates and secrets
- Key Vault generates a **self-signed certificate** (RSA 2048, 12-month validity, auto-renew 30 days before expiry)
- The AGW references the certificate directly from Key Vault via its secret ID
- **Port 80 (HTTP)** performs a permanent `301` redirect to HTTPS — no content is served over plain HTTP
- **Port 443 (HTTPS)** terminates TLS and forwards traffic to the VM on port 80

### WAF Policy

The AGW runs as **WAF_v2** with a linked WAF Policy that provides:

- **Custom rule** — blocks specific IPs before they reach the AGW
- **OWASP 3.2 managed rules** — protects against SQL injection, XSS and other common attacks
- **Prevention mode** — blocks immediately, does not just log

IP blocking is handled at the WAF level because the VM never sees the original client IP — it only sees the AGW private IP. Blocking at NSG level on the VM subnet would have no effect.

## Environments

| Environment | VM Size | Disk Type |
|---|---|---|
| QA | `Standard_B1s` | `Standard_LRS` |
| PROD | `Standard_D2s_v3` | `Premium_LRS` |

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

## Setup

### 0. Create the state storage (once)

Run the script in **Before you start** above. Each environment's `main.tf` then keeps its state in its own storage account (`backend "azurerm"`, container `tfstate`, key `terraform-agw-vm.tfstate`), accessed with your Entra ID login, no access keys.

### 1. Set your Azure subscription

```bash
az login
az account set --subscription "<YOUR_SUBSCRIPTION_ID>"
```

The account needs **Owner** or **User Access Administrator** on the subscription or resource group: Terraform creates the VM login role assignments, and Contributor cannot create role assignments.

### 2. Configure variables

No password to set. As committed, `terraform.tfvars` is in **lab mode**: `grant_deployer_login = true` lets whoever runs Terraform log in as admin, so it works without any group. The break-glass SSH key is read from `~/.ssh/id_rsa.pub`; create one with `ssh-keygen -t rsa -b 4096` if it does not exist.

### 3. Deploy QA

```bash
cd envs/qa/
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

### 4. Deploy PROD

```bash
cd envs/prod/
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

## Going to production

The design is already production's; only the lab shortcut changes:

1. **Groups** (owned by the identity team): `sg-vm-admins-<env>` (sudo) and optionally `sg-vm-users-<env>`.
2. In each `terraform.tfvars`: uncomment `entra_logins`, put the groups' Object IDs (`az ad group show --group sg-vm-admins-prod --query id -o tsv`) and set `grant_deployer_login = false`.
3. **Run from a pipeline**, one service connection per environment (workload identity federation, no secret), with an approval gate on prod. Nobody applies prod from a laptop.
4. People get admin access just-in-time: PIM for Groups on `sg-vm-admins-prod`.
