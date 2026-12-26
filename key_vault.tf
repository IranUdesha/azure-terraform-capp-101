# Secret values live in an existing Key Vault. Terraform only handles secret
# names and URIs, so the values never reach tfvars, plan output or state.
# Do not add azurerm_key_vault_secret data sources: they would store the values in state.

data "azurerm_key_vault" "main" {
  name                = var.key_vault_name
  resource_group_name = var.key_vault_resource_group_name
}

locals {
  key_vault_secrets_uri = "${trimsuffix(data.azurerm_key_vault.main.vault_uri, "/")}/secrets"
}

# One identity per app, so the public frontend cannot read the backend's secrets.
resource "azurerm_user_assigned_identity" "backend" {
  name                = "${var.capps_details["backend_app"].name}-id"
  location            = var.location
  resource_group_name = module.general.resource_group_name

  tags = {
    Environment = var.environment_type
  }
}

resource "azurerm_user_assigned_identity" "frontend" {
  name                = "${var.capps_details["frontend_app"].name}-id"
  location            = var.location
  resource_group_name = module.general.resource_group_name

  tags = {
    Environment = var.environment_type
  }
}

# Each identity can read only the secrets its own app uses.
resource "azurerm_role_assignment" "backend_secret" {
  for_each = toset(values(var.backend_key_vault_secrets))

  scope                = "${data.azurerm_key_vault.main.id}/secrets/${each.value}"
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.backend.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "frontend_secret" {
  for_each = toset(values(var.frontend_key_vault_secrets))

  scope                = "${data.azurerm_key_vault.main.id}/secrets/${each.value}"
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.frontend.principal_id
  principal_type       = "ServicePrincipal"
}
