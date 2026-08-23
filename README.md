
# azure-terraform-capp-101

This repository provisions Azure infrastructure for the azure-terraform-capp-101 project with Terraform. The current configuration creates a resource group, virtual network and subnets, a Log Analytics workspace, an Azure Container Apps environment, and Container Apps for backend, frontend, and Redis.

## Project architecture

The root module in `main.tf` composes the infrastructure in this order:

1. `modules/general` creates the resource group. The resource group is protected with `prevent_destroy = true`.
2. `modules/network` creates the virtual network and each subnet supplied through `var.subnets`.
3. The root module creates the Log Analytics workspace.
4. The root module creates the Container Apps environment and connects it to the `capp-tier` subnet.
5. The root module creates the Container App using the configured image, ingress, scaling, and revision settings.

Terraform state is stored remotely in the Azure Storage backend configured in `backend.tf`. Remote state allows engineers to share one state file and prevents state from being kept only on an individual workstation.

The `modules/con-app` directory exists as a module placeholder, but the current Container App resources are declared in the root `main.tf` and this module is not currently called.

## Design decisions

### Explicit Azure resource provider registration

The AzureRM provider sets `resource_provider_registrations = "none"` and explicitly lists only the providers currently needed by this project in `resource_providers_to_register`:

- `Microsoft.App`
- `Microsoft.OperationalInsights`

This is intentional. Terraform should register only the Azure resource providers required by the configuration, rather than automatically registering providers based on the provider's or HashiCorp's broader assumptions. Explicit registration reduces unexpected subscription changes, keeps the deployment's scope clear, and makes provider requirements reviewable. If a new Azure resource type is added, its provider must be added deliberately to this list after confirming that registration is approved for the target subscription.

### Version constraints

The AzureRM provider is constrained to `~> 4.1.0` and Terraform to `>= 1.1.0`. Keeping the provider version constrained avoids unreviewed provider behavior changes, while allowing compatible patch releases. Review and test any provider-version change before applying it to a shared environment.

### Remote state

The Azure Storage backend is used so state is shared and persists outside a local machine. The backend storage account, container, and state key are part of the deployment contract. Do not place secrets in `terraform.tfvars` or commit local state files.

### Resource protection

The resource group has `prevent_destroy = true` because destroying it would remove the entire environment. Network resources are currently destroyable, so changes to the VNet and subnets require particular care and should be reviewed with the impact on dependent resources in mind.

### Current sample application settings

The Container App currently uses `docker.io/library/nginx:latest`, allows external ingress, targets port `443`, and scales between zero and two replicas. These values make the repository useful as an infrastructure starting point, but they should be replaced or reviewed for the real application before production deployment. Pin production images to an immutable tag or digest and confirm that the container actually listens on the configured target port.

## Prerequisites

- Terraform `1.1.0` or later.
- Azure CLI, if Azure CLI authentication is used.
- An Azure subscription and permission to use the remote state storage account.
- Access to the subscription identified by the backend configuration in `backend.tf`.
- Approval to register `Microsoft.App` and `Microsoft.OperationalInsights`, if they are not already registered.
- A working Azure authentication context using either a service principal or an interactive Azure CLI login.

Before the first deployment, verify that the backend resource group, storage account, and `tfstates` container already exist. Backend initialization does not create those resources.

## Required permissions

The identity running Terraform needs:

- Permission to read and write blobs in the backend container, such as `Storage Blob Data Contributor` scoped to the `tfstates` container or storage account.
- Permission to read the subscription and resource group used by the deployment.
- Permission to create, update, read, and delete the resources managed by this repository, normally provided by `Contributor` at the target resource-group or subscription scope.
- Permission to register the required resource providers, specifically `Microsoft.App` and `Microsoft.OperationalInsights`, when they are not already registered. A subscription administrator can register them separately if the deployment identity should not have provider-registration permission.

The identity does not need `Owner` unless your organization requires it for a separate administrative task. Terraform also does not assign Azure RBAC roles in the current configuration, so `User Access Administrator` is not required for these files.

## Authentication options

### Option A: Service Principal via environment variables

Linux/macOS:

```bash
export ARM_CLIENT_ID="<client-id>"
export ARM_CLIENT_SECRET="<client-secret>"
export ARM_TENANT_ID="<tenant-id>"
export ARM_SUBSCRIPTION_ID="<subscription-id>"
```

PowerShell:

```powershell
Get-Content .env | Where-Object { $_ -and $_ -notmatch '^#' } | ForEach-Object {
  $name, $value = $_ -split '=', 2
  [Environment]::SetEnvironmentVariable($name.Trim(), $value.Trim(), "Process")
}
```

Validate:

```powershell
Get-ChildItem Env:ARM_*
```

### Option B: Azure CLI login

```powershell
az login
az account set --subscription "<subscription-id>"
```

For non-interactive automation, use a service principal or workload identity instead of a personal account. Never commit client secrets, certificates, or access keys.

## First-time setup

This repository commits only safe template files for local configuration. Before running Terraform for the first time, create local working files from templates:

```powershell
Copy-Item .\backend.tf.example .\backend.tf
Copy-Item .\terraform.tfvars.example .\terraform.tfvars
# Optional: use this comprehensive sample instead of terraform.tfvars.example
# Copy-Item .\variables.tf.example .\terraform.tfvars
Copy-Item .\.env.example .\.env
```

Then edit the local files with real values:

- `backend.tf`: remote state subscription/resource group/storage details.
- `terraform.tfvars`: environment names, network ranges, and all secret values.
- `.env`: local authentication variables for service-principal based Terraform auth.

## How to run

Run these commands from the repository root:

```powershell
terraform fmt -recursive
terraform init
terraform validate
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"
```

Review the plan carefully before applying it. To remove resources later, use `terraform destroy -var-file="terraform.tfvars"`; the resource-group lifecycle rule prevents accidental destruction of the resource group and may require an intentional code change before the full environment can be removed.

Useful commands:

```powershell
terraform output
terraform state list
terraform plan -var-file="terraform.tfvars" -out="plan.tfplan"
terraform apply "plan.tfplan"
```

## Configuration

Deployment values are loaded from local `terraform.tfvars` and correspond to the variables in `variables.tf`, including resource naming, networking, app configuration, and secrets. Start from `terraform.tfvars.example` or `variables.tf.example`, then keep the real `terraform.tfvars` local and uncommitted.

The main outputs are the resource group name, VNet details, subnet IDs, and Log Analytics workspace name.

## Operational guidance

- Always run `terraform plan` and review changes before `apply`.
- Use the remote backend consistently; do not run this project with a different local state file by accident.
- Coordinate changes to shared state and avoid concurrent applies unless your backend and workflow explicitly support them.
- Review subnet address ranges before changing them because dependent resources may become unreachable or require replacement.
- Keep provider and container image versions pinned and update them through a reviewed change.
- Store secrets in Azure Key Vault or the CI/CD secret store; do not add them to Terraform files or state unintentionally.

## Known gaps to resolve before production

- Replace the sample Nginx image and validate the application ingress target port.
- Decide whether the Container App should use managed identity, secrets, custom domains, and TLS configuration.
- Add CI validation and plan review, plus an approved apply workflow.
- Confirm whether the backend should use Azure AD authentication and state locking requirements for the team's automation identity.
- Add monitoring, alerting, backup/recovery expectations, and an environment-specific naming/tagging standard.
