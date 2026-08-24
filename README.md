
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
  - backend app (external ingress, TCP 8000)
  - frontend app (external ingress, auto transport)
  - redis app (internal only, TCP 6379)

Resource creation order and runtime wiring are implemented in main.tf.

## How it works

### Runtime architecture

- Backend and frontend container definitions come from capps_details in terraform.tfvars.
- Redis is created as a dedicated internal container app named redis.
- Backend receives REDIS_URL dynamically as redis://redis:6379/0.
- Frontend receives BACKEND_API_BASE_URL dynamically as http://backend-app-name:8000.

### Environment variables and secrets

- Non-secret values are passed from backend_env and frontend_env.
- Secret values are passed from backend_secrets and frontend_secrets.
- Secret keys are transformed to Container Apps secret names (lowercase, underscore to hyphen).
- Do not commit real secret values. Use local terraform.tfvars (gitignored) or CI secret injection.

### State management

- Terraform state is configured to use Azure Blob Storage backend in backend.tf.
- Backend resources must exist before terraform init runs.
- Team members must use the same backend configuration to avoid state drift.

## Repository structure

- main.tf: root resources and container app runtime wiring
- variables.tf: variable schema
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
4. Existing backend storage resources for state (resource group, storage account, container)

## One-time setup for a new engineer

1. Clone the repository.
2. Create local config files from templates:

```powershell
Copy-Item .\backend.tf.example .\backend.tf
Copy-Item .\terraform.tfvars.example .\terraform.tfvars
```

3. Edit backend.tf with your real backend state settings.
4. Edit terraform.tfvars with environment-specific values.
5. Keep backend.tf and terraform.tfvars local only (already covered by .gitignore).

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

1. Add or change entries in backend_secrets or frontend_secrets in local terraform.tfvars.
2. Keep key names stable when possible to avoid unnecessary churn.
3. Apply Terraform.

## Destroy behavior and safety

- Resource group has prevent_destroy enabled in modules/general/main.tf.
- Full destroy is intentionally blocked unless lifecycle protection is removed.
- Be careful with subnet CIDR changes since they can force replacement of dependent resources.

## Troubleshooting

### terraform init fails with Azure auth errors

Run az login first, then retry init.

### terraform init fails for backend

Confirm backend.tf values point to an existing storage account and container.

### Plan shows unexpected changes

1. Confirm correct subscription context in Azure CLI.
2. Confirm you are using the shared remote backend.
3. Run terraform state list to compare tracked resources.

## Security notes

- Never commit real secrets, tfstate files, or plan files.
- Prefer secret injection from CI or a vault for production workflows.
- Use immutable image tags or digests for production releases.
