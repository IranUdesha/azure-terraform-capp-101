output "vnet_id" {
  description = "Resource ID of the virtual network"
  value       = module.network.vnet_id
}

output "vnet_name" {
  description = "Name of the virtual network"
  value       = module.network.vnet_name
}

output "vnet_address_space" {
  description = "Address space of the virtual network"
  value       = module.network.vnet_address_space
}

output "subnet_ids" {
  description = "Map of subnet name => subnet resource ID"
  value       = module.network.subnet_ids
}

output "resource_group_name" {
  description = "Name of the resource group"
  value       = module.general.resource_group_name
}

output "log_analytics_workspace_name" {
  description = "Resource ID of the Log Analytics Workspace"
  value       = azurerm_log_analytics_workspace.log_analytics.name
}


