module "general" {
  #deploy general resources
  source = "./modules/general"

  rg_name          = var.resource_group_name
  rg_location      = var.location
  environment_type = var.environment_type
}

# Deploy the virtual network module

module "network" {
  source = "./modules/network"

  vnet_name          = var.vnet_name
  vnet_address_space = var.vnet_address_space
  vnet_location      = var.location
  vnet_rg_name       = module.general.resource_group_name
  subnets            = var.subnets
  subnet_delegations = {
    "capp-tier" = "Microsoft.App/environments"
  }
  environment_type = var.environment_type

  depends_on = [
    module.general
  ]
}

# Deploy log analytics workspace 
resource "azurerm_log_analytics_workspace" "log_analytics" {
  name                = "${var.con_app_environment_name}-law"
  location            = var.location
  resource_group_name = module.general.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30


  depends_on = [
    module.general
  ]

  tags = {
    Environment = var.environment_type
  }
}


# Deploy con app environment

resource "azurerm_container_app_environment" "con_app_env" {
  name                = var.con_app_environment_name
  location            = var.location
  resource_group_name = module.general.resource_group_name

  logs_destination           = "log-analytics"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.log_analytics.id

  infrastructure_subnet_id = module.network.subnet_ids["capp-tier"]

  # Consumption profile scaling is managed by Azure and does not accept min/max counts.
  workload_profile {
    workload_profile_type = "Consumption"
    name                  = "Consumption"
  }

  # Keep the environment publicly reachable. This is the supported
  # public-access setting in AzureRM 4.1.0.
  internal_load_balancer_enabled = false

  depends_on = [
    azurerm_log_analytics_workspace.log_analytics,
    module.general
  ]

  tags = {
    Environment = var.environment_type
  }
}


# Deploy the container apps 

# Deploy Redis container app for caching
resource "azurerm_container_app" "radis" {
  name = "redis"

  resource_group_name          = module.general.resource_group_name
  container_app_environment_id = azurerm_container_app_environment.con_app_env.id

  revision_mode = "Single"

  template {
    container {
      name    = "ai-portfolio-redis"
      image   = "docker.io/redis:7-alpine"
      cpu     = "0.5"
      memory  = "1.0Gi"
      command = ["redis-server", "--appendonly", "yes"]

    }

    min_replicas = 0
    max_replicas = 2

  }
  ingress {
    external_enabled = false
    transport        = "tcp"
    target_port      = 6379
    exposed_port     = 6379

    traffic_weight {
      revision_suffix = "dev"
      latest_revision = true
      percentage      = 100
    }

  }

  depends_on = [
    azurerm_container_app_environment.con_app_env,
    module.general
  ]

  tags = {
    Environment = var.environment_type
  }
}

# Deploy the backend App
resource "azurerm_container_app" "backend_app" {
  name = var.capps_details["backend_app"].name

  resource_group_name          = module.general.resource_group_name
  container_app_environment_id = azurerm_container_app_environment.con_app_env.id

  revision_mode = "Single"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.backend.id]
  }

  # Key Vault references, resolved at runtime by the app identity. The URIs have no
  # version, so a rotated secret is picked up without a Terraform change.
  dynamic "secret" {
    for_each = var.backend_key_vault_secrets
    content {
      name                = replace(lower(secret.key), "_", "-")
      identity            = azurerm_user_assigned_identity.backend.id
      key_vault_secret_id = "${local.key_vault_secrets_uri}/${secret.value}"
    }
  }

  template {
    cooldown_period_in_seconds = 900

    container {
      name   = var.capps_details["backend_app"].name
      image  = var.capps_details["backend_app"].image
      cpu    = var.capps_details["backend_app"].cpu
      memory = var.capps_details["backend_app"].ram


      dynamic "env" {
        for_each = merge(var.backend_env, {
          REDIS_URL = "redis://${azurerm_container_app.radis.name}:6379/0"
        })
        content {
          name  = env.key
          value = env.value
        }
      }

      # Add secrets as environment variables for the backend app
      dynamic "env" {
        for_each = var.backend_key_vault_secrets
        content {
          name        = env.key
          secret_name = replace(lower(env.key), "_", "-")
        }
      }
    }

    min_replicas = 0
    max_replicas = 2

  }
  ingress {
    external_enabled = false
    transport        = "tcp"
    target_port      = var.capps_details["backend_app"].target_port
    exposed_port     = 8000

    traffic_weight {
      revision_suffix = "dev"
      latest_revision = true
      percentage      = 100
    }

  }

  # The identity needs read access before the app resolves its secrets.
  depends_on = [azurerm_role_assignment.backend_secret]
}

# Deploy the frontend App
resource "azurerm_container_app" "frontend_app" {
  name = var.capps_details["frontend_app"].name

  resource_group_name          = module.general.resource_group_name
  container_app_environment_id = azurerm_container_app_environment.con_app_env.id

  revision_mode = "Single"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.frontend.id]
  }

  dynamic "secret" {
    for_each = var.frontend_key_vault_secrets
    content {
      name                = replace(lower(secret.key), "_", "-")
      identity            = azurerm_user_assigned_identity.frontend.id
      key_vault_secret_id = "${local.key_vault_secrets_uri}/${secret.value}"
    }
  }

  template {
    cooldown_period_in_seconds = 900

    container {
      name   = var.capps_details["frontend_app"].name
      image  = var.capps_details["frontend_app"].image
      cpu    = var.capps_details["frontend_app"].cpu
      memory = var.capps_details["frontend_app"].ram

      dynamic "env" {
        for_each = merge(var.frontend_env, {
          BACKEND_API_BASE_URL = "http://${azurerm_container_app.backend_app.name}:8000"
        })
        content {
          name  = env.key
          value = env.value
        }
      }
      dynamic "env" {
        for_each = var.frontend_key_vault_secrets
        content {
          name        = env.key
          secret_name = replace(lower(env.key), "_", "-")
        }
      }
    }

    min_replicas = 0
    max_replicas = 2

  }
  ingress {
    external_enabled = true
    transport        = "auto"
    target_port      = var.capps_details["frontend_app"].target_port

    traffic_weight {
      revision_suffix = "dev"
      latest_revision = true
      percentage      = 100
    }

  }

  # The identity needs read access before the app resolves its secrets.
  depends_on = [azurerm_role_assignment.frontend_secret]
}
