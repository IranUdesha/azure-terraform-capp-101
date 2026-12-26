
# azure-terraform-capp-101

Terraform project to deploy an Azure Container Apps environment with three containers:

1. Backend app
2. Frontend app
3. Redis app (internal)

This repository is focused on infrastructure provisioning and environment configuration. Application build and push pipelines are expected to be handled outside this repo.

## What this project deploys

The root module provisions:

1. Resource Group via modules/general
2. Virtual Network and subnets via modules/network
3. Log Analytics Workspace
4. Azure Container Apps Environment (connected to subnet capp-tier)
5. Three Azure Container Apps:
  - backend app (internal only, TCP 8000)
  - frontend app (external ingress, auto transport)
  - redis app (internal only, TCP 6379)
6. A managed identity for the backend and one for the frontend, each allowed to read only its own Key Vault secrets

The Key Vault itself is not created here. It must already exist.

Resource creation order and runtime wiring are implemented in main.tf.

## How it works

### Runtime architecture

- Backend and frontend container definitions come from capps_details in terraform.tfvars.
- Redis is created as a dedicated internal container app named redis.
- Backend receives REDIS_URL dynamically as redis://redis:6379/0.
- Frontend receives BACKEND_API_BASE_URL dynamically as http://backend-app-name:8000.

### Environment variables and secrets

- Non-secret values are passed from backend_env and frontend_env.
- Secret values are stored in an existing Azure Key Vault.
- backend_key_vault_secrets and frontend_key_vault_secrets map each environment variable to a Key Vault secret name. They hold names only, never values.
- Each app reads its secrets at runtime through its own managed identity, so the values do not enter terraform.tfvars, plan output or Terraform state.
- State is still sensitive, because it contains the Log Analytics workspace keys. Keep access to the state storage account restricted.

### State management

- Terraform state is configured to use Azure Blob Storage backend in backend.tf.
- Backend resources must exist before terraform init runs.
- Team members must use the same backend configuration to avoid state drift.

## Repository structure

- main.tf: root resources and container app runtime wiring
- key_vault.tf: Key Vault lookup, managed identities and secret access
- variables.tf.example: variable schema, copied to variables.tf locally
- outputs.tf: root outputs
- providers.tf: provider and version constraints
- backend.tf.example: backend template
- terraform.tfvars.example: values template for a new environment
- modules/general: resource group
- modules/network: vnet and subnets
- modules/con-app: currently not used by root module

## Prerequisites

1. Terraform 1.1.0 or newer
2. Azure CLI
3. Azure subscription with permissions to:
  - create/update resources in the target scope
  - access backend storage container blobs
  - register required providers if not already registered
  - create role assignments on the Key Vault (for example Role Based Access Control Administrator)
4. Existing backend storage resources for state (resource group, storage account, container)
5. Existing Key Vault that uses Azure RBAC for authorization and is reachable from the Container Apps environment

## One-time setup for a new engineer

1. Clone the repository.
2. Create local config files from templates:

```powershell
Copy-Item .\backend.tf.example .\backend.tf
Copy-Item .\variables.tf.example .\variables.tf
Copy-Item .\terraform.tfvars.example .\terraform.tfvars
```

3. Edit backend.tf with your real backend state settings.
4. Edit terraform.tfvars with environment-specific values, including key_vault_name and key_vault_resource_group_name.
5. Keep backend.tf, variables.tf and terraform.tfvars local only (already covered by .gitignore). The variables.tf files inside modules are committed.
6. Add the secrets to Key Vault as described below.

### Add the secrets to Key Vault

Sign in first (see Authentication). Your account needs the Key Vault Secrets Officer role on the vault. Every secret named in terraform.tfvars must exist before you run terraform apply. Repeat this for each one (needs PowerShell 7.1 or newer):

```powershell
$value = Read-Host "Secret value" -MaskInput
az keyvault secret set --vault-name "<key-vault-name>" --name "jwt-secret-key" --value $value --output none
```

## Authentication

Use one of the following.

### Option A: Azure CLI

```powershell
az login
az account set --subscription "<subscription-id>"
```

### Option B: Service principal environment variables

```powershell
$env:ARM_CLIENT_ID = "<client-id>"
$env:ARM_CLIENT_SECRET = "<client-secret>"
$env:ARM_TENANT_ID = "<tenant-id>"
$env:ARM_SUBSCRIPTION_ID = "<subscription-id>"
```

## Deploy workflow

Run from repository root:

```powershell
terraform fmt -recursive
terraform init
terraform validate
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"
```

If you want a custom state key per environment, pass backend config during init:

```powershell
terraform init -backend-config="key=capp/dev.terraform.tfstate"
```

## Verify deployment

1. Check Terraform outputs:

```powershell
terraform output
```

2. List created container apps:

```powershell
az containerapp list --resource-group "<resource-group-name>" --query "[].name" -o table
```

3. Get frontend FQDN:

```powershell
az containerapp show --name "<frontend-app-name>" --resource-group "<resource-group-name>" --query "properties.configuration.ingress.fqdn" -o tsv
```

## Updating apps

### Update image tags

1. Edit capps_details in terraform.tfvars.
2. Run terraform plan and terraform apply.

### Add or rotate secrets

To rotate a secret, set a new value in Key Vault under the same name. The references have no version, so Container Apps picks up the new version within 30 minutes and restarts the active revisions. No Terraform change is needed.

To add a secret:

1. Create it in Key Vault.
2. Add its environment variable and secret name to backend_key_vault_secrets or frontend_key_vault_secrets in terraform.tfvars.
3. Apply Terraform.

### Move from the older backend_secrets and frontend_secrets variables

1. Copy each value into Key Vault, then replace the old variables with the new maps in terraform.tfvars.
2. Copy variables.tf.example over your local variables.tf again.
3. Apply Terraform.
4. Rotate the secrets. Earlier state versions and backups still contain the old values.

## Destroy behavior and safety

- Resource group has prevent_destroy enabled in modules/general/main.tf.
- Full destroy is intentionally blocked unless lifecycle protection is removed.
- Be careful with subnet CIDR changes since they can force replacement of dependent resources.

## Troubleshooting

### terraform init fails with Azure auth errors

Run az login first, then retry init.

### terraform init fails for backend

Confirm backend.tf values point to an existing storage account and container.

### Container app fails to read a Key Vault secret

1. Confirm the secret exists in the vault under the exact name in terraform.tfvars.
2. Confirm the vault uses Azure RBAC, not access policies, and that its firewall allows the Container Apps environment.
3. On a first deployment, new role assignments can take a few minutes to take effect. Wait, then run terraform apply again.

### Plan shows unexpected changes

1. Confirm correct subscription context in Azure CLI.
2. Confirm you are using the shared remote backend.
3. Run terraform state list to compare tracked resources.

## Security notes

- Never commit real secrets, tfstate files, or plan files.
- Keep secret values in Key Vault. Do not read them with azurerm_key_vault_secret data sources, which would write them to state.
- Use immutable image tags or digests for production releases.
